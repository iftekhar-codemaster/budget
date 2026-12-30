import { Hono } from "hono";
import type { AuthEnv } from "../auth";
import { withTransaction, type QueryablePool } from "../db";
import {
  ApiError,
  assertBoolean,
  assertIntInRange,
  assertIsoTimestamp,
  assertNonEmptyString,
  assertNonNegativeInt,
  assertOptionalString,
  getPgErrorCode,
  isPlainObject,
  readJsonObject,
} from "../errors";
import {
  activeCycleWindow,
  normalizeBdPhone,
  serializeBudgetPlan,
  serializeContact,
  serializeLocalLoan,
  serializeSharedLoan,
  serializeTransaction,
  serializeUser,
  serializeWallet,
  toSafeInt,
  type BudgetPlanRow,
  type ContactRow,
  type LocalLoanRow,
  type SharedLoanRow,
  type UserProfileRow,
  type WalletTransactionRow,
} from "../serializers";
import {
  ensureDefaultWallets,
  ensureSyncedConnectionAndContacts,
  ensureUserProfile,
  fetchUserWallets,
  parseCategoryLimits,
  parseWalletInput,
} from "./helpers";

export function createMeRoutes(pool: QueryablePool): Hono<AuthEnv> {
  const routes = new Hono<AuthEnv>();

  routes.get("/bootstrap", async (c) => {
    const principal = c.get("user");

    const data = await withTransaction(pool, async (client) => {
      const profile = await ensureUserProfile(client, principal);
      await ensureDefaultWallets(client, profile.uid);

      const now = new Date();
      const cycle = activeCycleWindow(
        now,
        toSafeInt(profile.budget_cycle_start_day, "budgetCycleStartDay"),
      );
      await client.query(
        `INSERT INTO public.budget_plans (
           owner_uid, cycle_key, total_limit_paisa, start_date, end_date, category_limits_paisa
         ) VALUES ($1, $2, 0, $3, $4, '{}'::jsonb)
         ON CONFLICT (owner_uid, cycle_key) DO NOTHING`,
        [profile.uid, cycle.cycleKey, cycle.startDate, cycle.endDate],
      );

      const wallets = await fetchUserWallets(client, profile.uid);

      const txRes = await client.query<WalletTransactionRow>(
        `SELECT * FROM public.wallet_transactions
         WHERE owner_uid = $1
         ORDER BY occurred_at DESC, created_at DESC`,
        [profile.uid],
      );

      let contactsRes = await client.query<ContactRow>(
        `SELECT * FROM public.contacts
         WHERE owner_uid = $1
         ORDER BY is_pinned DESC, created_at DESC, id ASC`,
        [profile.uid],
      );

      // Auto-heal reciprocal contacts for any connection missing on this user's side.
      const existingConnIds = new Set<string>();
      for (const contact of contactsRes.rows) {
        if (contact.connection_id) {
          existingConnIds.add(contact.connection_id);
        }
      }
      const connectionsRes = await client.query<{
        id: string;
        user_a_uid: string;
        user_b_uid: string;
      }>(
        `SELECT id, user_a_uid, user_b_uid FROM public.connections
         WHERE user_a_uid = $1 OR user_b_uid = $1`,
        [profile.uid],
      );
      let healedAny = false;
      for (const conn of connectionsRes.rows) {
        if (!existingConnIds.has(conn.id)) {
          const peerUid =
            conn.user_a_uid === profile.uid ? conn.user_b_uid : conn.user_a_uid;
          await ensureSyncedConnectionAndContacts(client, profile.uid, peerUid);
          healedAny = true;
        }
      }
      if (healedAny) {
        contactsRes = await client.query<ContactRow>(
          `SELECT * FROM public.contacts
           WHERE owner_uid = $1
           ORDER BY is_pinned DESC, created_at DESC, id ASC`,
          [profile.uid],
        );
      }

      // Overlay live displayName/shortCode/payment numbers for synced contacts.
      const linkedUids = Array.from(
        new Set(
          contactsRes.rows
            .map((r) => r.linked_uid)
            .filter((u): u is string => typeof u === "string" && u.length > 0),
        ),
      );
      const liveProfileByUid = new Map<string, UserProfileRow>();
      if (linkedUids.length > 0) {
        const peerProfilesRes = await client.query<UserProfileRow>(
          `SELECT uid, display_name, short_code, phone_normalized, bkash_number, nagad_number
           FROM public.user_profiles
           WHERE uid = ANY($1)`,
          [linkedUids],
        );
        for (const peer of peerProfilesRes.rows) {
          liveProfileByUid.set(peer.uid, peer);
        }
      }

      const contactIdByConnection = new Map<string, string>();
      for (const contact of contactsRes.rows) {
        if (contact.connection_id) {
          contactIdByConnection.set(contact.connection_id, contact.id);
        }
      }

      const hydratedContacts = contactsRes.rows.map((contact) => {
        if (!contact.linked_uid) return contact;
        const live = liveProfileByUid.get(contact.linked_uid);
        if (!live) return contact;
        return {
          ...contact,
          display_name: live.display_name,
          short_code: live.short_code,
          phone_normalized: live.phone_normalized,
          bkash_number: live.bkash_number,
          nagad_number: live.nagad_number,
        };
      });

      const sharedLoansRes = await client.query<SharedLoanRow>(
        `SELECT * FROM public.shared_loans
         WHERE participant_a_uid = $1 OR participant_b_uid = $1
         ORDER BY occurred_at DESC, created_at DESC`,
        [profile.uid],
      );

      const localLoansRes = await client.query<LocalLoanRow>(
        `SELECT * FROM public.local_loans
         WHERE owner_uid = $1
         ORDER BY occurred_at DESC, created_at DESC`,
        [profile.uid],
      );

      const budgetPlansRes = await client.query<BudgetPlanRow>(
        `SELECT * FROM public.budget_plans
         WHERE owner_uid = $1
         ORDER BY start_date DESC`,
        [profile.uid],
      );

      return {
        user: serializeUser(profile),
        wallets: wallets.map(serializeWallet),
        transactions: txRes.rows.map(serializeTransaction),
        contacts: hydratedContacts.map(serializeContact),
        sharedLoans: sharedLoansRes.rows.map((row) =>
          serializeSharedLoan(row, profile.uid, contactIdByConnection),
        ),
        localLoans: localLoansRes.rows.map(serializeLocalLoan),
        budgetPlans: budgetPlansRes.rows.map(serializeBudgetPlan),
        serverTime: new Date().toISOString(),
      };
    });

    return c.json(data, 200);
  });

  routes.post("/me/setup", async (c) => {
    const principal = c.get("user");
    const body = await readJsonObject(c.req);

    const displayName = assertNonEmptyString(
      body.displayName,
      "displayName",
      60,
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
    const defaultWalletId = assertNonEmptyString(
      body.defaultWalletId,
      "defaultWalletId",
      100,
    );
    const budgetCycleStartDay = assertIntInRange(
      body.budgetCycleStartDay,
      "budgetCycleStartDay",
      1,
      28,
    );
    const nightlyReminderEnabled = assertBoolean(
      body.nightlyReminderEnabled,
      "nightlyReminderEnabled",
    );
    const nightlyReminderHour = assertIntInRange(
      body.nightlyReminderHour,
      "nightlyReminderHour",
      0,
      23,
    );
    const nightlyReminderMinute = assertIntInRange(
      body.nightlyReminderMinute,
      "nightlyReminderMinute",
      0,
      59,
    );

    if (!Array.isArray(body.wallets) || body.wallets.length === 0) {
      throw new ApiError(400, "wallets must be a non-empty array");
    }
    const parsedWallets = body.wallets.map((w, idx) =>
      parseWalletInput(w, `wallets[${idx}]`),
    );

    let parsedBudget: {
      cycleKey: string;
      totalLimitPaisa: number;
      startDate: Date;
      endDate: Date;
      categoryLimitsPaisa: Record<string, number>;
    } | null = null;

    if (body.budgetPlan !== undefined && body.budgetPlan !== null) {
      if (!isPlainObject(body.budgetPlan)) {
        throw new ApiError(400, "budgetPlan must be an object");
      }
      const cycleKey = assertNonEmptyString(
        body.budgetPlan.cycleKey,
        "budgetPlan.cycleKey",
        32,
      );
      const totalLimitPaisa = assertNonNegativeInt(
        body.budgetPlan.totalLimitPaisa,
        "budgetPlan.totalLimitPaisa",
      );
      const startDate = assertIsoTimestamp(
        body.budgetPlan.startDate,
        "budgetPlan.startDate",
      );
      const endDate = assertIsoTimestamp(
        body.budgetPlan.endDate,
        "budgetPlan.endDate",
      );
      if (endDate.getTime() < startDate.getTime()) {
        throw new ApiError(
          400,
          "budgetPlan.endDate must be >= budgetPlan.startDate",
        );
      }
      const categoryLimitsPaisa = parseCategoryLimits(
        body.budgetPlan.categoryLimitsPaisa,
      );
      parsedBudget = {
        cycleKey,
        totalLimitPaisa,
        startDate,
        endDate,
        categoryLimitsPaisa,
      };
    }

    const result = await withTransaction(pool, async (client) => {
      await ensureUserProfile(client, principal);

      await client.query(
        `UPDATE public.wallets SET is_default = false, updated_at = now() WHERE owner_uid = $1`,
        [principal.uid],
      );

      for (const w of parsedWallets) {
        await client.query(
          `INSERT INTO public.wallets (
             owner_uid, id, name, type, balance_paisa, account_number,
             custom_color_value, is_default, is_archived, updated_at
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, now())
           ON CONFLICT (owner_uid, id) DO UPDATE SET
             name = EXCLUDED.name,
             type = EXCLUDED.type,
             balance_paisa = EXCLUDED.balance_paisa,
             account_number = EXCLUDED.account_number,
             custom_color_value = EXCLUDED.custom_color_value,
             is_default = EXCLUDED.is_default,
             is_archived = EXCLUDED.is_archived,
             created_at = now(),
             updated_at = now()`,
          [
            principal.uid,
            w.id,
            w.name,
            w.type,
            w.balancePaisa,
            w.accountNumber,
            w.customColorValue,
            w.id === defaultWalletId,
            w.isArchived,
          ],
        );
      }

      const defaultWalletCheck = await client.query<{ id: string }>(
        `UPDATE public.wallets
         SET is_default = true, updated_at = now()
         WHERE owner_uid = $1 AND id = $2
         RETURNING id`,
        [principal.uid, defaultWalletId],
      );
      if (defaultWalletCheck.rows.length === 0) {
        throw new ApiError(
          400,
          `defaultWalletId '${defaultWalletId}' does not match any user wallet`,
        );
      }

      let budgetRow: BudgetPlanRow | null = null;
      if (parsedBudget) {
        const budgetRes = await client.query<BudgetPlanRow>(
          `INSERT INTO public.budget_plans (
             owner_uid, cycle_key, total_limit_paisa, start_date, end_date,
             category_limits_paisa, updated_at
           ) VALUES ($1, $2, $3, $4, $5, $6::jsonb, now())
           ON CONFLICT (owner_uid, cycle_key) DO UPDATE SET
             total_limit_paisa = EXCLUDED.total_limit_paisa,
             start_date = EXCLUDED.start_date,
             end_date = EXCLUDED.end_date,
             category_limits_paisa = EXCLUDED.category_limits_paisa,
             updated_at = now()
           RETURNING *`,
          [
            principal.uid,
            parsedBudget.cycleKey,
            parsedBudget.totalLimitPaisa,
            parsedBudget.startDate,
            parsedBudget.endDate,
            JSON.stringify(parsedBudget.categoryLimitsPaisa),
          ],
        );
        budgetRow = budgetRes.rows[0];
      }

      const userRes = await client.query<UserProfileRow>(
        `UPDATE public.user_profiles SET
           display_name = $2,
           phone_normalized = $3,
           bkash_number = $4,
           nagad_number = $5,
           default_wallet_id = $6,
           budget_cycle_start_day = $7,
           nightly_reminder_enabled = $8,
           nightly_reminder_hour = $9,
           nightly_reminder_minute = $10,
           onboarding_completed = true,
           updated_at = now()
         WHERE uid = $1
         RETURNING *`,
        [
          principal.uid,
          displayName,
          phoneNormalized,
          bkashNumber,
          nagadNumber,
          defaultWalletId,
          budgetCycleStartDay,
          nightlyReminderEnabled,
          nightlyReminderHour,
          nightlyReminderMinute,
        ],
      );

      const wallets = await fetchUserWallets(client, principal.uid);
      return {
        user: serializeUser(userRes.rows[0]),
        wallets: wallets.map(serializeWallet),
        budgetPlan: budgetRow ? serializeBudgetPlan(budgetRow) : null,
      };
    });

    return c.json(result, 200);
  });

  routes.patch("/me/profile", async (c) => {
    const principal = c.get("user");
    const body = await readJsonObject(c.req);

    const sets: string[] = [];
    const params: unknown[] = [principal.uid];
    let nextDefaultWalletId: string | null = null;

    const pushSet = (column: string, value: unknown) => {
      params.push(value);
      sets.push(`${column} = $${params.length}`);
    };

    if ("displayName" in body) {
      pushSet(
        "display_name",
        assertNonEmptyString(body.displayName, "displayName", 60),
      );
    }
    if ("shortCode" in body) {
      const code = assertNonEmptyString(
        body.shortCode,
        "shortCode",
        10,
      ).toUpperCase();
      if (code.length < 6 || code.length > 10) {
        throw new ApiError(400, "shortCode must be 6 to 10 characters");
      }
      pushSet("short_code", code);
    }
    if ("phoneNormalized" in body) {
      pushSet(
        "phone_normalized",
        normalizeBdPhone(
          assertOptionalString(body.phoneNormalized, "phoneNormalized", 30),
        ),
      );
    }
    if ("bkashNumber" in body) {
      pushSet(
        "bkash_number",
        normalizeBdPhone(
          assertOptionalString(body.bkashNumber, "bkashNumber", 30),
        ),
      );
    }
    if ("nagadNumber" in body) {
      pushSet(
        "nagad_number",
        normalizeBdPhone(
          assertOptionalString(body.nagadNumber, "nagadNumber", 30),
        ),
      );
    }
    if ("photoUrl" in body) {
      pushSet(
        "photo_url",
        assertOptionalString(body.photoUrl, "photoUrl", 512),
      );
    }
    if ("budgetCycleStartDay" in body) {
      pushSet(
        "budget_cycle_start_day",
        assertIntInRange(
          body.budgetCycleStartDay,
          "budgetCycleStartDay",
          1,
          28,
        ),
      );
    }
    if ("defaultWalletId" in body) {
      nextDefaultWalletId = assertNonEmptyString(
        body.defaultWalletId,
        "defaultWalletId",
        100,
      );
      pushSet("default_wallet_id", nextDefaultWalletId);
    }
    if ("nightlyReminderEnabled" in body) {
      pushSet(
        "nightly_reminder_enabled",
        assertBoolean(body.nightlyReminderEnabled, "nightlyReminderEnabled"),
      );
    }
    if ("nightlyReminderHour" in body) {
      pushSet(
        "nightly_reminder_hour",
        assertIntInRange(body.nightlyReminderHour, "nightlyReminderHour", 0, 23),
      );
    }
    if ("nightlyReminderMinute" in body) {
      pushSet(
        "nightly_reminder_minute",
        assertIntInRange(
          body.nightlyReminderMinute,
          "nightlyReminderMinute",
          0,
          59,
        ),
      );
    }
    if ("onboardingCompleted" in body) {
      pushSet(
        "onboarding_completed",
        assertBoolean(body.onboardingCompleted, "onboardingCompleted"),
      );
    }

    const updated = await withTransaction(pool, async (client) => {
      if (sets.length === 0) {
        const res = await client.query<UserProfileRow>(
          `SELECT * FROM public.user_profiles WHERE uid = $1`,
          [principal.uid],
        );
        if (res.rows.length === 0) {
          throw new ApiError(404, "User profile not found");
        }
        return res.rows[0];
      }

      if (nextDefaultWalletId !== null) {
        const exists = await client.query<{ id: string }>(
          `SELECT id FROM public.wallets WHERE owner_uid = $1 AND id = $2`,
          [principal.uid, nextDefaultWalletId],
        );
        if (exists.rows.length > 0) {
          await client.query(
            `UPDATE public.wallets
             SET is_default = (id = $2), updated_at = now()
             WHERE owner_uid = $1`,
            [principal.uid, nextDefaultWalletId],
          );
        }
      }

      try {
        const res = await client.query<UserProfileRow>(
          `UPDATE public.user_profiles
           SET ${sets.join(", ")}, updated_at = now()
           WHERE uid = $1
           RETURNING *`,
          params,
        );
        if (res.rows.length === 0) {
          throw new ApiError(404, "User profile not found");
        }
        return res.rows[0];
      } catch (err) {
        if (getPgErrorCode(err) === "23505") {
          throw new ApiError(409, "Short code is already taken");
        }
        throw err;
      }
    });

    return c.json({ user: serializeUser(updated) }, 200);
  });

  routes.delete("/me", async (c) => {
    const principal = c.get("user");

    await withTransaction(pool, async (client) => {
      await client.query(
        `DELETE FROM neon_auth."user" WHERE id = $1 RETURNING id`,
        [principal.uid],
      );
      await client.query(
        `DELETE FROM public.user_profiles WHERE uid = $1`,
        [principal.uid],
      );
    });

    return c.json({ deleted: true, uid: principal.uid }, 200);
  });

  return routes;
}
