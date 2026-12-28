#!/usr/bin/env python3
"""Generate HisabMate Wallet Logo assets for Android & Web.

Produces:
- Legacy Android launcher mipmaps (mdpi..xxxhdpi)
- Android Adaptive Icon foreground & monochrome layers (mdpi..xxxhdpi)
- Android notification status-bar small icon ic_stat_wallet (mdpi..xxxhdpi)
- Android native splash center emblem splash_logo (mdpi..xxxhdpi)
- Web favicon and PWA icons (regular & maskable)
"""

from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res"
WEB_ICONS = ROOT / "web" / "icons"

INDIGO_START = (0x7B, 0x72, 0xF7)
INDIGO_END = (0x90, 0x87, 0xFF)
APRICOT = (0xF7, 0xC5, 0x78, 255)
OBSIDIAN = (0x14, 0x15, 0x19, 255)
WHITE = (255, 255, 255, 255)
TRANSPARENT = (0, 0, 0, 0)


def make_gradient_bg(size: int) -> Image.Image:
    """Diagonal linear gradient from #7B72F7 (top-left) to #9087FF (bottom-right)."""
    img = Image.new("RGBA", (size, size), TRANSPARENT)
    px = img.load()
    denom = max(1, (size - 1) * 2)
    for y in range(size):
        for x in range(size):
            t = (x + y) / denom
            r = int(round(INDIGO_START[0] + (INDIGO_END[0] - INDIGO_START[0]) * t))
            g = int(round(INDIGO_START[1] + (INDIGO_END[1] - INDIGO_START[1]) * t))
            b = int(round(INDIGO_START[2] + (INDIGO_END[2] - INDIGO_START[2]) * t))
            px[x, y] = (r, g, b, 255)
    return img


def draw_wallet_glyph(
    size: int,
    *,
    wallet_scale: float = 0.56,
    mono: bool = False,
    knockout_dot: bool = False,
) -> Image.Image:
    """Draw a crisp rounded wallet logo centered on a transparent canvas."""
    s = 4  # 4x supersampling for razor-sharp anti-aliasing
    w = size * s
    canvas = Image.new("RGBA", (w, w), TRANSPARENT)
    draw = ImageDraw.Draw(canvas)

    # Wallet dimensions relative to icon width
    bw = w * wallet_scale
    bh = bw * 0.78
    cx = w / 2.0
    cy = w / 2.0 + bw * 0.04

    left = cx - bw / 2.0
    right = cx + bw / 2.0
    top = cy - bh / 2.0
    bottom = cy + bh / 2.0
    radius = bw * 0.17

    # Top-left folded back flap (subtle pocket lip peeking above main body)
    flap_left = left + bw * 0.08
    flap_right = right - bw * 0.14
    flap_top = top - bh * 0.16
    flap_bottom = top + bh * 0.18
    flap_color = WHITE if mono else (238, 236, 255, 255)
    draw.rounded_rectangle(
        [flap_left, flap_top, flap_right, flap_bottom],
        radius=radius * 0.75,
        fill=flap_color,
    )

    # Main wallet body
    draw.rounded_rectangle(
        [left, top, right, bottom],
        radius=radius,
        fill=WHITE,
    )

    # Right-side clasp strap tab
    strap_w = bw * 0.34
    strap_h = bh * 0.34
    strap_left = right - strap_w + bw * 0.04
    strap_right = right + bw * 0.04
    strap_top = cy - strap_h / 2.0
    strap_bottom = cy + strap_h / 2.0
    strap_r = strap_h * 0.42

    if mono:
        # Punched-out clasp border so the monochrome silhouette clearly reads as a wallet
        gap = bw * 0.032
        draw.rounded_rectangle(
            [strap_left - gap, strap_top - gap, strap_right + gap, strap_bottom + gap],
            radius=strap_r + gap * 0.5,
            fill=TRANSPARENT,
        )
        draw.rounded_rectangle(
            [strap_left, strap_top, strap_right, strap_bottom],
            radius=strap_r,
            fill=WHITE,
        )
        dot_cx = strap_left + strap_h * 0.48
        dot_cy = cy
        dot_r = strap_h * 0.18
        draw.ellipse(
            [dot_cx - dot_r, dot_cy - dot_r, dot_cx + dot_r, dot_cy + dot_r],
            fill=TRANSPARENT,
        )
    else:
        # Subtle shadow border under strap for crisp separation against white wallet
        draw.rounded_rectangle(
            [strap_left - bw * 0.015, strap_top - bw * 0.015, strap_right, strap_bottom + bw * 0.015],
            radius=strap_r,
            fill=(123, 114, 247, 55),
        )
        draw.rounded_rectangle(
            [strap_left, strap_top, strap_right, strap_bottom],
            radius=strap_r,
            fill=APRICOT,
        )
        dot_cx = strap_left + strap_h * 0.46
        dot_cy = cy
        dot_r = strap_h * 0.16
        dot_fill = TRANSPARENT if knockout_dot else OBSIDIAN
        draw.ellipse(
            [dot_cx - dot_r, dot_cy - dot_r, dot_cx + dot_r, dot_cy + dot_r],
            fill=dot_fill,
        )

    if not mono:
        # Subtle stitch accent line along the top inside edge of the wallet
        stitch_y = top + bh * 0.15
        stitch_margin = bw * 0.14
        draw.line(
            [(left + stitch_margin, stitch_y), (right - stitch_margin * 1.4, stitch_y)],
            fill=(123, 114, 247, 48),
            width=max(1, int(bw * 0.032)),
        )

    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def make_squircle_icon(size: int, corner_ratio: float = 0.24, wallet_scale: float = 0.56) -> Image.Image:
    """Rounded gradient squircle icon for legacy mipmaps, splash emblem, and web."""
    s = 4
    w = size * s
    grad = make_gradient_bg(w)
    if corner_ratio > 0:
        mask = Image.new("L", (w, w), 0)
        md = ImageDraw.Draw(mask)
        md.rounded_rectangle([0, 0, w - 1, w - 1], radius=w * corner_ratio, fill=255)
        bg = Image.new("RGBA", (w, w), TRANSPARENT)
        bg.paste(grad, (0, 0), mask)
    else:
        bg = grad

    base = bg.resize((size, size), Image.Resampling.LANCZOS)
    glyph = draw_wallet_glyph(size, wallet_scale=wallet_scale, mono=False)
    base.alpha_composite(glyph)
    return base


def save_png(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, format="PNG", optimize=True)


def main() -> None:
    densities = {
        "mdpi": 1.0,
        "hdpi": 1.5,
        "xhdpi": 2.0,
        "xxhdpi": 3.0,
        "xxxhdpi": 4.0,
    }

    # 1. Legacy Android launcher icons (48dp base)
    for name, scale in densities.items():
        px = int(round(48 * scale))
        save_png(make_squircle_icon(px, corner_ratio=0.24, wallet_scale=0.58), RES / f"mipmap-{name}" / "ic_launcher.png")

    # 2. Android adaptive foreground & monochrome icons (108dp canvas; inner 66dp safe zone)
    for name, scale in densities.items():
        px = int(round(108 * scale))
        fg = draw_wallet_glyph(px, wallet_scale=0.44, mono=False)
        mono = draw_wallet_glyph(px, wallet_scale=0.44, mono=True)
        save_png(fg, RES / f"drawable-{name}" / "ic_launcher_foreground.png")
        save_png(mono, RES / f"drawable-{name}" / "ic_launcher_monochrome.png")

    # 3. Android notification small status-bar icon (24dp base, pure white alpha mask)
    for name, scale in densities.items():
        px = int(round(24 * scale))
        stat = draw_wallet_glyph(px, wallet_scale=0.80, mono=True, knockout_dot=True)
        save_png(stat, RES / f"drawable-{name}" / "ic_stat_wallet.png")

    # 4. Android native splash center emblem (96dp base rounded badge)
    for name, scale in densities.items():
        px = int(round(96 * scale))
        splash = make_squircle_icon(px, corner_ratio=0.26, wallet_scale=0.58)
        save_png(splash, RES / f"drawable-{name}" / "splash_logo.png")

    # 5. Web icons & favicon
    save_png(make_squircle_icon(64, corner_ratio=0.24, wallet_scale=0.60), ROOT / "web" / "favicon.png")
    save_png(make_squircle_icon(192, corner_ratio=0.24, wallet_scale=0.58), WEB_ICONS / "Icon-192.png")
    save_png(make_squircle_icon(512, corner_ratio=0.24, wallet_scale=0.58), WEB_ICONS / "Icon-512.png")
    save_png(make_squircle_icon(192, corner_ratio=0.0, wallet_scale=0.52), WEB_ICONS / "Icon-maskable-192.png")
    save_png(make_squircle_icon(512, corner_ratio=0.0, wallet_scale=0.52), WEB_ICONS / "Icon-maskable-512.png")

    print("Generated all HisabMate Wallet Logo brand assets.")


if __name__ == "__main__":
    main()
