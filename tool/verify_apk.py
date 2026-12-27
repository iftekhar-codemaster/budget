#!/usr/bin/env python3
"""Verify structural ZIP integrity, APK Signing Block contents, and v1 JAR signatures."""

from __future__ import annotations

import struct
import sys
from pathlib import Path

EOCD_SIG = b"PK\x05\x06"
CD_SIG = b"PK\x01\x02"
LFH_SIG = b"PK\x03\x04"
APK_SIG_BLOCK_MAGIC = b"APK Sig Block 42"
PLAY_DEPENDENCY_BLOCK_ID = 0x504B4453
MAX_LFH_EXTRA_LEN = 4


def verify_apk(apk_path: Path) -> list[str]:
    errors: list[str] = []
    if not apk_path.is_file():
        return [f"APK file not found: {apk_path}"]

    data = apk_path.read_bytes()
    file_size = len(data)

    # 1. EOCD check: exists, zero trailing bytes, matches cd_offset + cd_size.
    eocd_pos = data.rfind(EOCD_SIG)
    if eocd_pos < 0:
        return ["Missing End of Central Directory (PK\\x05\\x06) signature."]

    if file_size != eocd_pos + 22:
        errors.append(
            f"Unexpected trailing bytes after EOCD: file_size={file_size}, "
            f"eocd_end={eocd_pos + 22} (trailing={file_size - (eocd_pos + 22)})."
        )

    if eocd_pos + 22 > file_size:
        errors.append("Truncated EOCD record.")
        return errors

    (
        _disk_no,
        _cd_disk,
        _disk_entries,
        cd_count,
        cd_size,
        cd_offset,
        comment_len,
    ) = struct.unpack_from("<HHHHIIH", data, eocd_pos + 4)

    if comment_len != 0:
        errors.append(f"Unexpected ZIP comment length: {comment_len} (expected 0).")

    if eocd_pos != cd_offset + cd_size:
        errors.append(
            f"Central Directory does not end at EOCD: eocd_pos={eocd_pos}, "
            f"cd_offset+cd_size={cd_offset + cd_size}."
        )

    if cd_offset + cd_size > file_size:
        errors.append("Central Directory extends past end of file.")
        return errors

    # 2. Central Directory & Local File Header verification + 3. LFH extra-field limit.
    pos = cd_offset
    cd_end = cd_offset + cd_size
    parsed_entries = 0
    oversized_extras: list[tuple[str, int]] = []
    has_manifest = False
    has_sf = False
    has_sig_cert = False

    while parsed_entries < cd_count:
        if pos + 46 > cd_end:
            errors.append(
                f"Truncated Central Directory entry at index {parsed_entries} (offset {pos})."
            )
            break

        sig = data[pos : pos + 4]
        if sig != CD_SIG:
            errors.append(
                f"Unexpected CD signature at entry {parsed_entries} (offset {pos}): "
                f"{sig.hex()} (expected {CD_SIG.hex()})."
            )
            break

        (
            _ver_made,
            _ver_need,
            cd_flags,
            cd_method,
            _cd_mtime,
            _cd_mdate,
            cd_crc,
            cd_comp_size,
            cd_uncomp_size,
            cd_fname_len,
            cd_extra_len,
            cd_comment_len,
            _disk_no,
            _int_attr,
            _ext_attr,
            lfh_offset,
        ) = struct.unpack_from("<HHHHHHIIIHHHHHII", data, pos + 4)

        name_start = pos + 46
        name_end = name_start + cd_fname_len
        next_pos = name_end + cd_extra_len + cd_comment_len
        if next_pos > cd_end:
            errors.append(f"CD entry {parsed_entries} extends past Central Directory end.")
            break

        fname = data[name_start:name_end].decode("utf-8", errors="replace")
        pos = next_pos
        parsed_entries += 1

        # Track v1 JAR signature files in META-INF/
        if fname == "META-INF/MANIFEST.MF":
            has_manifest = True
        elif fname.startswith("META-INF/") and "/" not in fname[len("META-INF/") :]:
            upper_name = fname.upper()
            if upper_name.endswith(".SF"):
                has_sf = True
            elif upper_name.endswith((".RSA", ".EC", ".DSA")):
                has_sig_cert = True

        # Check LFH
        if lfh_offset + 30 > cd_offset:
            errors.append(
                f"Entry '{fname}' LFH offset {lfh_offset} is out of bounds (cd_offset={cd_offset})."
            )
            continue

        lfh_sig = data[lfh_offset : lfh_offset + 4]
        if lfh_sig != LFH_SIG:
            errors.append(
                f"Entry '{fname}' unexpected LFH signature at offset {lfh_offset}: "
                f"{lfh_sig.hex()} (expected {LFH_SIG.hex()})."
            )
            continue

        (
            _lfh_ver,
            lfh_flags,
            lfh_method,
            _lfh_mtime,
            _lfh_mdate,
            lfh_crc,
            lfh_comp_size,
            lfh_uncomp_size,
            lfh_fname_len,
            lfh_extra_len,
        ) = struct.unpack_from("<HHHHHIIIHH", data, lfh_offset + 4)

        if (
            lfh_flags != cd_flags
            or lfh_method != cd_method
            or lfh_crc != cd_crc
            or lfh_comp_size != cd_comp_size
            or lfh_uncomp_size != cd_uncomp_size
            or lfh_fname_len != cd_fname_len
        ):
            errors.append(
                f"Entry '{fname}' LFH/CD metadata mismatch: "
                f"CD=(flags={cd_flags:#x}, method={cd_method}, crc={cd_crc:#x}, "
                f"csize={cd_comp_size}, usize={cd_uncomp_size}, flen={cd_fname_len}) "
                f"LFH=(flags={lfh_flags:#x}, method={lfh_method}, crc={lfh_crc:#x}, "
                f"csize={lfh_comp_size}, usize={lfh_uncomp_size}, flen={lfh_fname_len})."
            )

        if lfh_extra_len > MAX_LFH_EXTRA_LEN:
            oversized_extras.append((fname, lfh_extra_len))

    if parsed_entries != cd_count:
        errors.append(f"Parsed {parsed_entries} CD entries, expected {cd_count}.")

    if oversized_extras:
        preview = ", ".join(f"{name} ({length}B)" for name, length in oversized_extras[:5])
        suffix = f" (+{len(oversized_extras) - 5} more)" if len(oversized_extras) > 5 else ""
        errors.append(
            f"Found {len(oversized_extras)} entries with oversized LFH extra-field padding "
            f"(>{MAX_LFH_EXTRA_LEN}B): {preview}{suffix}."
        )

    # 4. APK Signing Block check: exists right before cd_offset, no 0x504b4453 block.
    if cd_offset < 32 or data[cd_offset - 16 : cd_offset] != APK_SIG_BLOCK_MAGIC:
        errors.append("Missing APK Signing Block ('APK Sig Block 42') immediately before CD.")
    else:
        block_size_footer = struct.unpack_from("<Q", data, cd_offset - 24)[0]
        sig_block_start = cd_offset - block_size_footer - 8
        if sig_block_start < 0 or sig_block_start + 8 > cd_offset - 24:
            errors.append(
                f"Invalid APK Signing Block footer size: {block_size_footer} (cd_offset={cd_offset})."
            )
        else:
            block_size_header = struct.unpack_from("<Q", data, sig_block_start)[0]
            if block_size_header != block_size_footer:
                errors.append(
                    f"APK Signing Block size mismatch: header={block_size_header}, footer={block_size_footer}."
                )
            p = sig_block_start + 8
            block_pairs_end = cd_offset - 24
            while p < block_pairs_end:
                if p + 12 > block_pairs_end:
                    errors.append(f"Truncated APK Signing Block pair at offset {p}.")
                    break
                pair_len = struct.unpack_from("<Q", data, p)[0]
                if pair_len < 4 or p + 8 + pair_len > block_pairs_end:
                    errors.append(f"Invalid APK Signing Block pair length {pair_len} at offset {p}.")
                    break
                pair_id = struct.unpack_from("<I", data, p + 8)[0]
                if pair_id == PLAY_DEPENDENCY_BLOCK_ID:
                    errors.append(
                        f"APK Signing Block contains Play dependency metadata block "
                        f"({PLAY_DEPENDENCY_BLOCK_ID:#010x}, {pair_len} bytes)."
                    )
                p += 8 + pair_len

    # 5. JAR v1 signature files check.
    missing_v1: list[str] = []
    if not has_manifest:
        missing_v1.append("META-INF/MANIFEST.MF")
    if not has_sf:
        missing_v1.append("META-INF/*.SF")
    if not has_sig_cert:
        missing_v1.append("META-INF/*.{RSA,EC,DSA}")
    if missing_v1:
        errors.append(f"Missing JAR v1 signature file(s): {', '.join(missing_v1)}.")

    if not errors:
        print(
            f"OK: {apk_path.name} ({file_size} bytes, {parsed_entries} entries) — "
            f"EOCD/CD/LFH valid, max LFH extra <= {MAX_LFH_EXTRA_LEN}B, "
            f"no 0x504b4453 block, v1 JAR signatures present."
        )

    return errors


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <path/to/app.apk>", file=sys.stderr)
        return 2

    apk_path = Path(sys.argv[1])
    errors = verify_apk(apk_path)
    if errors:
        print(f"FAILED: {apk_path} has {len(errors)} violation(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
