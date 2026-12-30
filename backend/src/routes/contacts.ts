import { Hono } from "hono";
import type { AuthEnv } from "../auth";
import { withTransaction, type QueryablePool } from "../db";
import {
  ApiError,
  assertBoolean,
  assertNonEmptyString,
  assertOptionalString,
  assertUuid,
  readJsonObject,
} from "../errors";
import {
  normalizeBdPhone,
  serializeContact,
  serializeDirectoryUser,
  type ContactRow,
  type LocalLoanRow,
  type SharedLoanRow,
  type UserProfileRow,
} from "../serializers";
import { ensureSyncedConnectionAndContacts, ensureUserProfile } from "./helpers";

export function createContactRoutes(pool: QueryablePool): Hono<AuthEnv> {
  const routes = new Hono<AuthEnv>();

  routes.get("/directory/lookup", async (c) => {
    const rawQ = (c.req.query("q") ?? "").trim();
    if (rawQ.length === 0) {
      return c.json({ user: null }, 200);
    }

    const upperCode = rawQ.toUpperCase();
    const byCode = await pool.query<UserProfileRow>(
      `SELECT uid, display_name, short_code, phone_normalized, bkash_number, nagad_number, photo_url
       FROM public.user_profiles
       WHERE upper(short_code) = $1
       LIMIT 1`,
      [upperCode],
    );
    if (byCode.rows.length > 0) {
      return c.json({ user: serializeDirectoryUser(byCode.rows[0]) }, 200);
    }

    const normalizedPhone = normalizeBdPhone(rawQ);
    if (normalizedPhone && normalizedPhone.length >= 7) {
      const byPhone = await pool.query<UserProfileRow>(
        `SELECT uid, display_name, short_code, phone_normalized, bkash_number, nagad_number, photo_url
         FROM public.user_profiles
         WHERE phone_normalized = $1
         LIMIT 1`,
        [normalizedPhone],
      );
      if (byPhone.rows.length > 0) {
        return c.json({ user: serializeDirectoryUser(byPhone.rows[0]) }, 200);
      }
    }

    return c.json({ user: null }, 200);
  });

  routes.post("/contacts/offline", async (c) => {
    const { uid } = c.get("user");
    const body = await readJsonObject(c.req);

    const id = assertNonEmptyString(body.id, "id", 100);
    const displayName = assertNonEmptyString(
      body.displayName,
      "displayName",
      80,
    );
    const phoneNormalized = normalizeBdPhone(
      assertOptionalString(body.phoneNormalized, "phoneNormalized", 30),
    );
    const bkashNumber = normalizeBdPhone(
      assertOptionalString(body.bkashNumber, "bkashNumber", 30),
    );
    const nagadNumber = normalizeBdPhone(
      assertOptionalString(body.nagadNumber, "nagadNumber", 30),
    );
    const roleTag = assertOptionalString(body.roleTag, "roleTag", 40);
    const isPinned =
      body.isPinned === undefined
        ? false
        : assertBoolean(body.isPinned, "isPinned");

    const { contact, created } = await withTransaction(pool, async (client) => {
      const inserted = await client.query<ContactRow>(
        `INSERT INTO public.contacts (
           owner_uid, id, display_name, phone_normalized, bkash_number, nagad_number,
           is_pinned, linked_uid, connection_id, short_code, role_tag
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, NULL, NULL, NULL, $8)
         ON CONFLICT (owner_uid, id) DO NOTHING
         RETURNING *`,
        [
          uid,
          id,
          displayName,
          phoneNormalized,
          bkashNumber,
          nagadNumber,
          isPinned,
          roleTag,
        ],
      );
      if (inserted.rows.length > 0) {
        return { contact: inserted.rows[0], created: true };
      }
      const existing = await client.query<ContactRow>(
        `SELECT * FROM public.contacts WHERE owner_uid = $1 AND id = $2`,
        [uid, id],
      );
      return { contact: existing.rows[0], created: false };
    });

    return c.json({ contact: serializeContact(contact) }, created ? 201 : 200);
  });

  routes.post("/contacts/link", async (c) => {
    const principal = c.get("user");
    const body = await readJsonObject(c.req);

    const targetUid = assertUuid(body.targetUid, "targetUid");
    if (targetUid === principal.uid) {
      throw new ApiError(400, "Cannot link yourself as a contact");
    }
    const isPinned =
      body.isPinned === undefined
        ? true
        : assertBoolean(body.isPinned, "isPinned");
    const roleTag = assertOptionalString(body.roleTag, "roleTag", 40);

    const result = await withTransaction(pool, async (client) => {
      await ensureUserProfile(client, principal);
      return ensureSyncedConnectionAndContacts(client, principal.uid, targetUid, {
        isPinned,
        roleTag,
        updateCallerMetadata: true,
      });
    });

    return c.json(
      {
        contact: serializeContact(result.callerContact),
        connectionId: result.connectionId,
      },
      200,
    );
  });

  routes.patch("/contacts/:id/pin", async (c) => {
    const { uid } = c.get("user");
    const contactId = assertNonEmptyString(c.req.param("id"), "id", 100);
    const body = await readJsonObject(c.req);
    const isPinned = assertBoolean(body.isPinned, "isPinned");

    const updated = await pool.query<ContactRow>(
      `UPDATE public.contacts
       SET is_pinned = $1, updated_at = now()
       WHERE owner_uid = $2 AND id = $3
       RETURNING *`,
      [isPinned, uid, contactId],
    );
    if (updated.rows.length === 0) {
      throw new ApiError(404, "Contact not found");
    }

    return c.json({ contact: serializeContact(updated.rows[0]) }, 200);
  });

  routes.patch("/contacts/:id", async (c) => {
    const { uid } = c.get("user");
    const contactId = assertNonEmptyString(c.req.param("id"), "id", 100);
    const body = await readJsonObject(c.req);

    const hasDisplayName = Object.prototype.hasOwnProperty.call(
      body,
      "displayName",
    );
    const hasPhone = Object.prototype.hasOwnProperty.call(
      body,
      "phoneNormalized",
    );
    const hasBkash = Object.prototype.hasOwnProperty.call(body, "bkashNumber");
    const hasNagad = Object.prototype.hasOwnProperty.call(body, "nagadNumber");
    const hasRoleTag = Object.prototype.hasOwnProperty.call(body, "roleTag");
    const hasIsPinned = Object.prototype.hasOwnProperty.call(body, "isPinned");

    const displayName = hasDisplayName
      ? assertNonEmptyString(body.displayName, "displayName", 80)
      : undefined;
    const phoneNormalized = hasPhone
      ? normalizeBdPhone(
          assertOptionalString(body.phoneNormalized, "phoneNormalized", 30),
        )
      : undefined;
    const bkashNumber = hasBkash
      ? normalizeBdPhone(
          assertOptionalString(body.bkashNumber, "bkashNumber", 30),
        )
      : undefined;
    const nagadNumber = hasNagad
      ? normalizeBdPhone(
          assertOptionalString(body.nagadNumber, "nagadNumber", 30),
        )
      : undefined;
    const roleTag = hasRoleTag
      ? assertOptionalString(body.roleTag, "roleTag", 40)
      : undefined;
    const isPinned = hasIsPinned
      ? assertBoolean(body.isPinned, "isPinned")
      : undefined;

    const updated = await withTransaction(pool, async (client) => {
      const existingRes = await client.query<ContactRow>(
        `SELECT * FROM public.contacts WHERE owner_uid = $1 AND id = $2`,
        [uid, contactId],
      );
      if (existingRes.rows.length === 0) {
        throw new ApiError(404, "Contact not found");
      }
      const existing = existingRes.rows[0];
      const isSynced = existing.linked_uid !== null;

      const setClauses: string[] = [];
      const params: unknown[] = [uid, contactId];
      const pushParam = (col: string, val: unknown): void => {
        params.push(val);
        setClauses.push(`${col} = $${params.length}`);
      };

      if (!isSynced) {
        if (hasDisplayName) pushParam("display_name", displayName);
        if (hasPhone) pushParam("phone_normalized", phoneNormalized ?? null);
        if (hasBkash) pushParam("bkash_number", bkashNumber ?? null);
        if (hasNagad) pushParam("nagad_number", nagadNumber ?? null);
      }
      if (hasRoleTag) pushParam("role_tag", roleTag ?? null);
      if (hasIsPinned) pushParam("is_pinned", isPinned);

      if (setClauses.length === 0) {
        return existing;
      }

      setClauses.push("updated_at = now()");
      const res = await client.query<ContactRow>(
        `UPDATE public.contacts
         SET ${setClauses.join(", ")}
         WHERE owner_uid = $1 AND id = $2
         RETURNING *`,
        params,
      );
      return res.rows[0];
    });

    return c.json({ contact: serializeContact(updated) }, 200);
  });

  routes.delete("/contacts/:id", async (c) => {
    const { uid } = c.get("user");
    const contactId = assertNonEmptyString(c.req.param("id"), "id", 100);

    await withTransaction(pool, async (client) => {
      const existingRes = await client.query<ContactRow>(
        `SELECT * FROM public.contacts WHERE owner_uid = $1 AND id = $2`,
        [uid, contactId],
      );
      if (existingRes.rows.length === 0) {
        throw new ApiError(404, "Contact not found");
      }
      const contact = existingRes.rows[0];

      if (contact.connection_id !== null) {
        const loansRes = await client.query<SharedLoanRow>(
          `SELECT * FROM public.shared_loans
           WHERE connection_id = $1 AND is_deleted = false`,
          [contact.connection_id],
        );
        let net = 0n;
        let pendingCount = 0;
        for (const loan of loansRes.rows) {
          const amount = BigInt(loan.amount_paisa);
          if (loan.entry_type === "loan") {
            if (loan.lender_uid === uid) net += amount;
            else if (loan.borrower_uid === uid) net -= amount;
          } else {
            if (loan.lender_uid === uid) net -= amount;
            else if (loan.borrower_uid === uid) net += amount;
          }
          if (
            loan.counterparty_uid === uid &&
            loan.counterparty_resolution === "pending"
          ) {
            pendingCount++;
          }
        }
        if (net !== 0n || pendingCount > 0) {
          throw new ApiError(
            409,
            "Settle the remaining balance and resolve pending entries before deleting this contact.",
          );
        }

        await client.query(
          `DELETE FROM public.connections
           WHERE id = $1 AND (user_a_uid = $2 OR user_b_uid = $2)`,
          [contact.connection_id, uid],
        );
      } else {
        const loansRes = await client.query<LocalLoanRow>(
          `SELECT * FROM public.local_loans
           WHERE owner_uid = $1 AND contact_id = $2 AND is_deleted = false`,
          [uid, contactId],
        );
        let net = 0n;
        for (const loan of loansRes.rows) {
          const amount = BigInt(loan.amount_paisa);
          if (loan.entry_type === "loan") {
            if (loan.lender_id === uid) net += amount;
            else if (loan.borrower_id === uid) net -= amount;
          } else {
            if (loan.lender_id === uid) net -= amount;
            else if (loan.borrower_id === uid) net += amount;
          }
        }
        if (net !== 0n) {
          throw new ApiError(
            409,
            "Settle the remaining balance and resolve pending entries before deleting this contact.",
          );
        }

        await client.query(
          `DELETE FROM public.contacts WHERE owner_uid = $1 AND id = $2`,
          [uid, contactId],
        );
      }
    });

    return c.json({ deleted: true, id: contactId }, 200);
  });

  return routes;
}
