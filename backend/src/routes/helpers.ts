import type { AuthPrincipal } from "../auth";
import type { QueryableClient } from "../db";
import {
  ApiError,
  assertArgbColor,
  assertNonEmptyString,
  assertNonNegativeInt,
  assertOptionalString,
  assertSafeInt,
  assertWalletType,
  getPgErrorCode,
  isPlainObject,
  type WalletTypeWire,
} from "../errors";
import {
  canonicalConnectionId,
  generateShortCode,
  sanitizeDisplayName,
  type ContactRow,
  type UserProfileRow,
  type WalletRow,
} from "../serializers";

export interface ValidatedWalletInput {
  id: string;
  name: string;
  type: WalletTypeWire;
  balancePaisa: number;
  accountNumber: string | null;
  customColorValue: number | null;
  isDefault: boolean;
  isArchived: boolean;
}

export function parseWalletInput(
  raw: unknown,
  label: string,
): ValidatedWalletInput {
  if (!isPlainObject(raw)) {
    throw new ApiError(400, `${label} must be an object`);
  }
  const id = assertNonEmptyString(raw.id, `${label}.id`, 100);
  const name = assertNonEmptyString(raw.name, `${label}.name`, 60);
  const type = assertWalletType(raw.type, `${label}.type`);
  const balancePaisa = assertSafeInt(raw.balancePaisa, `${label}.balancePaisa`);
  const accountNumber = assertOptionalString(
    raw.accountNumber,
    `${label}.accountNumber`,
    40,
  );
  const customColorValue = assertArgbColor(
    raw.customColorValue,
    `${label}.customColorValue`,
  );
  const isDefault =
    raw.isDefault === undefined
      ? false
      : typeof raw.isDefault === "boolean"
        ? raw.isDefault
        : (() => {
            throw new ApiError(400, `${label}.isDefault must be a boolean`);
          })();
  const isArchived =
    raw.isArchived === undefined
      ? false
      : typeof raw.isArchived === "boolean"
        ? raw.isArchived
        : (() => {
            throw new ApiError(400, `${label}.isArchived must be a boolean`);
          })();

  return {
    id,
    name,
    type,
    balancePaisa,
    accountNumber,
    customColorValue,
    isDefault,
    isArchived,
  };
}

export function parseCategoryLimits(raw: unknown): Record<string, number> {
  if (raw === undefined || raw === null) {
    return {};
  }
  if (!isPlainObject(raw)) {
    throw new ApiError(400, "categoryLimitsPaisa must be an object");
  }
  const parsed: Record<string, number> = {};
  for (const [key, val] of Object.entries(raw)) {
    const cleanKey = key.trim();
    if (cleanKey.length === 0 || cleanKey.length > 64) {
      throw new ApiError(400, "Invalid category key in categoryLimitsPaisa");
    }
    parsed[cleanKey] = assertNonNegativeInt(
      val,
      `categoryLimitsPaisa.${cleanKey}`,
    );
  }
  return parsed;
}

export async function ensureUserProfile(
  client: QueryableClient,
  principal: AuthPrincipal,
): Promise<UserProfileRow> {
  const existing = await client.query<UserProfileRow>(
    `SELECT * FROM public.user_profiles WHERE uid = $1`,
    [principal.uid],
  );
  if (existing.rows.length > 0) {
    return existing.rows[0];
  }

  const authUserRes = await client.query<{
    id: string;
    name: string | null;
    email: string | null;
    image: string | null;
  }>(
    `SELECT id, name, email, image FROM neon_auth."user" WHERE id = $1`,
    [principal.uid],
  );
  if (authUserRes.rows.length === 0) {
    throw new ApiError(401, "Account not found");
  }
  const authUser = authUserRes.rows[0];
  const email = authUser.email ?? (principal.email || null);
  const displayName = sanitizeDisplayName(
    authUser.name ?? principal.name,
    email,
  );
  const photoUrl = authUser.image ?? null;

  for (let attempt = 0; attempt < 8; attempt++) {
    const shortCode = generateShortCode();
    await client.query(`SAVEPOINT sp_profile_seed`);
    try {
      const inserted = await client.query<UserProfileRow>(
        `INSERT INTO public.user_profiles (
           uid, display_name, short_code, email, photo_url
         ) VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (uid) DO NOTHING
         RETURNING *`,
        [principal.uid, displayName, shortCode, email, photoUrl],
      );
      await client.query(`RELEASE SAVEPOINT sp_profile_seed`);
      if (inserted.rows.length > 0) {
        return inserted.rows[0];
      }
      const raced = await client.query<UserProfileRow>(
        `SELECT * FROM public.user_profiles WHERE uid = $1`,
        [principal.uid],
      );
      if (raced.rows.length > 0) {
        return raced.rows[0];
      }
    } catch (err) {
      await client.query(`ROLLBACK TO SAVEPOINT sp_profile_seed`);
      await client.query(`RELEASE SAVEPOINT sp_profile_seed`);
      if (getPgErrorCode(err) === "23505") {
        continue;
      }
      throw err;
    }
  }

  throw new ApiError(500, "Failed to allocate unique short code");
}

export async function ensureDefaultWallets(
  client: QueryableClient,
  uid: string,
): Promise<void> {
  const existing = await client.query<{ id: string }>(
    `SELECT id FROM public.wallets WHERE owner_uid = $1 LIMIT 1`,
    [uid],
  );
  if (existing.rows.length > 0) {
    return;
  }

  const defaults: ReadonlyArray<{
    id: string;
    name: string;
    type: WalletTypeWire;
    isDefault: boolean;
  }> = [
    { id: "wallet_cash", name: "Hand Cash", type: "handCash", isDefault: true },
    { id: "wallet_bkash", name: "bKash", type: "bkash", isDefault: false },
    { id: "wallet_nagad", name: "Nagad", type: "nagad", isDefault: false },
  ];

  for (const w of defaults) {
    await client.query(
      `INSERT INTO public.wallets (
         owner_uid, id, name, type, balance_paisa, is_default, is_archived
       ) VALUES ($1, $2, $3, $4, 0, $5, false)
       ON CONFLICT (owner_uid, id) DO NOTHING`,
      [uid, w.id, w.name, w.type, w.isDefault],
    );
  }
}

export async function fetchUserWallets(
  client: QueryableClient,
  uid: string,
): Promise<WalletRow[]> {
  const res = await client.query<WalletRow>(
    `SELECT * FROM public.wallets
     WHERE owner_uid = $1
     ORDER BY
       CASE id
         WHEN 'wallet_cash' THEN 0
         WHEN 'wallet_bkash' THEN 1
         WHEN 'wallet_nagad' THEN 2
         ELSE 3
       END,
       created_at ASC,
       id ASC`,
    [uid],
  );
  return res.rows;
}

export async function fetchContactIdByConnectionMap(
  client: QueryableClient,
  uid: string,
): Promise<Map<string, string>> {
  const res = await client.query<{ id: string; connection_id: string }>(
    `SELECT id, connection_id FROM public.contacts
     WHERE owner_uid = $1 AND connection_id IS NOT NULL`,
    [uid],
  );
  const map = new Map<string, string>();
  for (const row of res.rows) {
    map.set(row.connection_id, row.id);
  }
  return map;
}

export async function ensureSyncedConnectionAndContacts(
  client: QueryableClient,
  callerUid: string,
  targetUid: string,
  options?: {
    isPinned?: boolean;
    roleTag?: string | null;
    updateCallerMetadata?: boolean;
  },
): Promise<{
  connectionId: string;
  userA: string;
  userB: string;
  callerContact: ContactRow;
  callerProfile: UserProfileRow;
  targetProfile: UserProfileRow;
}> {
  const { connectionId, userA, userB } = canonicalConnectionId(
    callerUid,
    targetUid,
  );

  const profilesRes = await client.query<UserProfileRow>(
    `SELECT * FROM public.user_profiles WHERE uid IN ($1, $2)`,
    [callerUid, targetUid],
  );
  const callerProfile = profilesRes.rows.find((r) => r.uid === callerUid);
  const targetProfile = profilesRes.rows.find((r) => r.uid === targetUid);

  if (!targetProfile) {
    throw new ApiError(404, "Target user not found");
  }
  if (!callerProfile) {
    throw new ApiError(404, "Caller user profile not found");
  }

  await client.query(
    `INSERT INTO public.connections (id, user_a_uid, user_b_uid)
     VALUES ($1, $2, $3)
     ON CONFLICT (id) DO UPDATE SET updated_at = now()`,
    [connectionId, userA, userB],
  );

  const callerContactId = `c_${targetUid}`;
  const targetContactId = `c_${callerUid}`;
  const desiredRole = options?.roleTag ?? "Hostel Mate";
  const desiredPinned = options?.isPinned ?? true;

  // Caller's contact row pointing to targetUid
  let callerContact: ContactRow;
  if (options?.updateCallerMetadata) {
    const callerRes = await client.query<ContactRow>(
      `INSERT INTO public.contacts (
         owner_uid, id, display_name, phone_normalized, bkash_number, nagad_number,
         is_pinned, linked_uid, connection_id, short_code, role_tag
       ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
       ON CONFLICT (owner_uid, connection_id) WHERE connection_id IS NOT NULL
       DO UPDATE SET
         display_name = EXCLUDED.display_name,
         phone_normalized = EXCLUDED.phone_normalized,
         bkash_number = EXCLUDED.bkash_number,
         nagad_number = EXCLUDED.nagad_number,
         short_code = EXCLUDED.short_code,
         is_pinned = public.contacts.is_pinned OR EXCLUDED.is_pinned,
         role_tag = COALESCE($12, public.contacts.role_tag, EXCLUDED.role_tag),
         updated_at = now()
       RETURNING *`,
      [
        callerUid,
        callerContactId,
        targetProfile.display_name,
        targetProfile.phone_normalized,
        targetProfile.bkash_number,
        targetProfile.nagad_number,
        desiredPinned,
        targetUid,
        connectionId,
        targetProfile.short_code,
        desiredRole,
        options.roleTag ?? null,
      ],
    );
    callerContact = callerRes.rows[0];
  } else {
    const inserted = await client.query<ContactRow>(
      `INSERT INTO public.contacts (
         owner_uid, id, display_name, phone_normalized, bkash_number, nagad_number,
         is_pinned, linked_uid, connection_id, short_code, role_tag
       ) VALUES ($1, $2, $3, $4, $5, $6, true, $7, $8, $9, 'Hostel Mate')
       ON CONFLICT (owner_uid, connection_id) WHERE connection_id IS NOT NULL
       DO NOTHING
       RETURNING *`,
      [
        callerUid,
        callerContactId,
        targetProfile.display_name,
        targetProfile.phone_normalized,
        targetProfile.bkash_number,
        targetProfile.nagad_number,
        targetUid,
        connectionId,
        targetProfile.short_code,
      ],
    );
    if (inserted.rows.length > 0) {
      callerContact = inserted.rows[0];
    } else {
      const existing = await client.query<ContactRow>(
        `SELECT * FROM public.contacts WHERE owner_uid = $1 AND connection_id = $2`,
        [callerUid, connectionId],
      );
      callerContact = existing.rows[0];
    }
  }

  // Reciprocal contact row for targetUid pointing back to callerUid (pinned by default on first add)
  await client.query(
    `INSERT INTO public.contacts (
       owner_uid, id, display_name, phone_normalized, bkash_number, nagad_number,
       is_pinned, linked_uid, connection_id, short_code, role_tag
     ) VALUES ($1, $2, $3, $4, $5, $6, true, $7, $8, $9, 'Hostel Mate')
     ON CONFLICT (owner_uid, connection_id) WHERE connection_id IS NOT NULL
     DO UPDATE SET
       display_name = EXCLUDED.display_name,
       phone_normalized = EXCLUDED.phone_normalized,
       bkash_number = EXCLUDED.bkash_number,
       nagad_number = EXCLUDED.nagad_number,
       short_code = EXCLUDED.short_code,
       updated_at = now()`,
    [
      targetUid,
      targetContactId,
      callerProfile.display_name,
      callerProfile.phone_normalized,
      callerProfile.bkash_number,
      callerProfile.nagad_number,
      callerUid,
      connectionId,
      callerProfile.short_code,
    ],
  );

  return {
    connectionId,
    userA,
    userB,
    callerContact,
    callerProfile,
    targetProfile,
  };
}
