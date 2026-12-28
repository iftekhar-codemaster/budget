import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { existsSync } from "node:fs";
import { resolve } from "node:path";
import pg from "pg";

interface AuthSession {
  uid: string;
  email: string;
  cookieHeader: string;
  jwt: string;
}

function loadEnvIfNeeded(): void {
  const envLocalPath = resolve(process.cwd(), ".env.local");
  if (
    (!process.env.NEON_AUTH_BASE_URL || !process.env.DATABASE_URL_UNPOOLED) &&
    existsSync(envLocalPath) &&
    typeof process.loadEnvFile === "function"
  ) {
    process.loadEnvFile(envLocalPath);
  }
}

function extractCookieHeader(headers: Headers): string {
  const rawCookies =
    typeof headers.getSetCookie === "function"
      ? headers.getSetCookie()
      : headers.get("set-cookie")
        ? [headers.get("set-cookie")!]
        : [];
  const pairs = rawCookies
    .map((entry) => entry.split(";")[0]?.trim() ?? "")
    .filter((pair) => pair.includes("="));
  return pairs.join("; ");
}

async function signUpAndGetToken(
  authBaseUrl: string,
  origin: string,
  name: string,
  email: string,
): Promise<AuthSession> {
  // Never log password, cookie, or JWT!
  const password = `Hm!${randomBytes(18).toString("base64url")}9a`;

  const signUpRes = await fetch(`${authBaseUrl}/sign-up/email`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Origin: origin,
    },
    body: JSON.stringify({ name, email, password }),
  });
  assert.equal(
    signUpRes.status,
    200,
    `Neon Auth sign-up failed with HTTP ${signUpRes.status}`,
  );
  const cookieHeader = extractCookieHeader(signUpRes.headers);
  assert.ok(cookieHeader.length > 0, "Expected session cookie from Neon Auth sign-up");

  const signUpBody = (await signUpRes.json()) as {
    user?: { id?: string };
  };
  const uid = signUpBody.user?.id?.toLowerCase() ?? "";
  assert.ok(uid.length > 0, "Expected user.id from Neon Auth sign-up");

  const tokenRes = await fetch(`${authBaseUrl}/token`, {
    method: "GET",
    headers: {
      Cookie: cookieHeader,
      Origin: origin,
    },
  });
  assert.equal(
    tokenRes.status,
    200,
    `Neon Auth /token failed with HTTP ${tokenRes.status}`,
  );
  const tokenBody = (await tokenRes.json()) as { token?: string };
  const jwt = tokenBody.token ?? "";
  assert.ok(jwt.length > 0, "Expected EdDSA JWT from Neon Auth /token");

  return { uid, email, cookieHeader, jwt };
}

async function signOut(
  authBaseUrl: string,
  origin: string,
  session: AuthSession,
): Promise<void> {
  const res = await fetch(`${authBaseUrl}/sign-out`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Origin: origin,
      Cookie: session.cookieHeader,
    },
    body: "{}",
  });
  assert.equal(res.status, 200, `Neon Auth sign-out failed with HTTP ${res.status}`);
}

async function apiJson(
  apiBaseUrl: string,
  method: string,
  path: string,
  jwt?: string,
  body?: unknown,
): Promise<{ status: number; json: Record<string, unknown> }> {
  const headers: Record<string, string> = {};
  if (jwt) headers.Authorization = `Bearer ${jwt}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";

  const res = await fetch(`${apiBaseUrl}${path}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json: Record<string, unknown> = {};
  try {
    json = JSON.parse(text) as Record<string, unknown>;
  } catch {
    json = { raw: text.slice(0, 200) };
  }
  return { status: res.status, json };
}

async function runLiveSmoke(): Promise<void> {
  loadEnvIfNeeded();

  const rawApiUrl = process.env.HISABMATE_API_URL ?? process.argv[2] ?? "";
  const apiBaseUrl = rawApiUrl.replace(/\/+$/, "");
  const authBaseUrl = (process.env.NEON_AUTH_BASE_URL ?? "").replace(/\/+$/, "");
  const dbUrlUnpooled = process.env.DATABASE_URL_UNPOOLED ?? "";

  assert.ok(apiBaseUrl.startsWith("https://"), "HISABMATE_API_URL (https://...) is required");
  assert.ok(authBaseUrl.startsWith("https://"), "NEON_AUTH_BASE_URL is required");
  assert.ok(dbUrlUnpooled.length > 0, "DATABASE_URL_UNPOOLED is required for cleanup");

  const origin = (process.env.NEON_AUTH_ORIGIN ?? new URL(apiBaseUrl).origin).replace(/\/+$/, "");
  const runId = `${Date.now()}-${randomBytes(4).toString("hex")}`;
  const emailA = `smoke-a-${runId}@hisabmate.local`;
  const emailB = `smoke-b-${runId}@hisabmate.local`;

  let sessionA: AuthSession | null = null;
  let sessionB: AuthSession | null = null;

  try {
    // 1. Public /health
    const health = await apiJson(apiBaseUrl, "GET", "/health");
    assert.equal(health.status, 200, "GET /health should return 200");
    assert.deepEqual(health.json, { ok: true, service: "hisabmate-api" });
    console.log("[smoke] 1/12 GET /health -> 200 OK");

    // 2. Unauthenticated /v1/bootstrap -> 401
    const unauth = await apiJson(apiBaseUrl, "GET", "/v1/bootstrap");
    assert.equal(unauth.status, 401, "Unauthenticated GET /v1/bootstrap must return 401");
    console.log("[smoke] 2/12 Unauthenticated GET /v1/bootstrap -> 401 OK");

    // 3. Sign up disposable User A & User B via live Neon Auth + exchange JWT
    sessionA = await signUpAndGetToken(authBaseUrl, origin, "Smoke Rafi", emailA);
    sessionB = await signUpAndGetToken(authBaseUrl, origin, "Smoke Nabil", emailB);
    console.log("[smoke] 3/12 Live Neon Auth sign-up + /token for 2 users -> OK");

    // 4. Bootstrap both users
    const bootA = await apiJson(apiBaseUrl, "GET", "/v1/bootstrap", sessionA.jwt);
    const bootB = await apiJson(apiBaseUrl, "GET", "/v1/bootstrap", sessionB.jwt);
    assert.equal(bootA.status, 200);
    assert.equal(bootB.status, 200);
    const userA = bootA.json.user as Record<string, unknown>;
    const userB = bootB.json.user as Record<string, unknown>;
    assert.equal(userA.onboardingCompleted, false);
    assert.equal((bootA.json.wallets as unknown[]).length, 3);
    const shortCodeB = String(userB.shortCode);
    console.log("[smoke] 4/12 GET /v1/bootstrap auto-seed for 2 users -> OK");

    // 5. Setup wizard for both users (including BIGINT ARGB color 0xFF6366F1)
    const setupA = await apiJson(apiBaseUrl, "POST", "/v1/me/setup", sessionA.jwt, {
      displayName: "Smoke Rafi",
      phoneNormalized: "+8801711998877",
      bkashNumber: "01711998877",
      defaultWalletId: "wallet_cash",
      budgetCycleStartDay: 1,
      nightlyReminderEnabled: true,
      nightlyReminderHour: 22,
      nightlyReminderMinute: 0,
      wallets: [
        { id: "wallet_cash", name: "Hand Cash", type: "handCash", balancePaisa: 100000, isDefault: true, isArchived: false },
        { id: "wallet_bkash", name: "bKash", type: "bkash", balancePaisa: 50000, isDefault: false, isArchived: false },
        { id: "wallet_nagad", name: "Nagad", type: "nagad", balancePaisa: 0, isDefault: false, isArchived: false },
        { id: "wallet_custom_smoke", name: "Rocket", type: "custom", balancePaisa: 10000, customColorValue: 0xff6366f1, isDefault: false, isArchived: false },
      ],
      budgetPlan: {
        cycleKey: "2026-12-01",
        totalLimitPaisa: 600000,
        startDate: "2026-12-01T00:00:00.000Z",
        endDate: "2026-12-31T23:59:59.000Z",
        categoryLimitsPaisa: { meal_dining: 300000, tong_snacks: 50000 },
      },
    });
    assert.equal(setupA.status, 200);
    assert.equal((setupA.json.user as Record<string, unknown>).onboardingCompleted, true);

    const setupB = await apiJson(apiBaseUrl, "POST", "/v1/me/setup", sessionB.jwt, {
      displayName: "Smoke Nabil",
      defaultWalletId: "wallet_cash",
      budgetCycleStartDay: 1,
      nightlyReminderEnabled: true,
      nightlyReminderHour: 22,
      nightlyReminderMinute: 0,
      wallets: [
        { id: "wallet_cash", name: "Hand Cash", type: "handCash", balancePaisa: 20000, isDefault: true, isArchived: false },
        { id: "wallet_bkash", name: "bKash", type: "bkash", balancePaisa: 0, isDefault: false, isArchived: false },
        { id: "wallet_nagad", name: "Nagad", type: "nagad", balancePaisa: 0, isDefault: false, isArchived: false },
      ],
    });
    assert.equal(setupB.status, 200);
    console.log("[smoke] 5/12 POST /v1/me/setup atomic onboarding -> OK");

    // 6. Expense + idempotent retry
    const expId = `smoke_exp_${randomUUID()}`;
    const exp1 = await apiJson(apiBaseUrl, "POST", "/v1/transactions/expense", sessionA.jwt, {
      id: expId,
      walletId: "wallet_cash",
      amountPaisa: 4000,
      categoryId: "tong_snacks",
      note: "Tong tea",
      occurredAt: new Date().toISOString(),
    });
    assert.equal(exp1.status, 201);
    assert.equal((exp1.json.wallet as Record<string, unknown>).balancePaisa, 96000);
    assert.equal((exp1.json.transaction as Record<string, unknown>).countsTowardBudget, true);

    const expRetry = await apiJson(apiBaseUrl, "POST", "/v1/transactions/expense", sessionA.jwt, {
      id: expId,
      walletId: "wallet_cash",
      amountPaisa: 4000,
      categoryId: "tong_snacks",
      note: "Tong tea",
    });
    assert.equal(expRetry.status, 200);
    assert.equal((expRetry.json.wallet as Record<string, unknown>).balancePaisa, 96000);
    console.log("[smoke] 6/12 POST /v1/transactions/expense + idempotent retry -> OK");

    // 7. Transfer with Cash-Out fee
    const xferId = `smoke_xfer_${randomUUID()}`;
    const xfer = await apiJson(apiBaseUrl, "POST", "/v1/transactions/transfer", sessionA.jwt, {
      id: xferId,
      fromWalletId: "wallet_bkash",
      toWalletId: "wallet_cash",
      transferAmountPaisa: 10000,
      feePaisa: 185,
      note: "bKash Cash-Out",
    });
    assert.equal(xfer.status, 201);
    assert.equal((xfer.json.fromWallet as Record<string, unknown>).balancePaisa, 39815);
    assert.equal((xfer.json.toWallet as Record<string, unknown>).balancePaisa, 106000);
    const xferTxs = xfer.json.transactions as Array<Record<string, unknown>>;
    assert.equal(xferTxs.length, 2);
    assert.equal(xferTxs[0].countsTowardBudget, false);
    assert.equal(xferTxs[1].countsTowardBudget, true);
    assert.equal(xferTxs[1].categoryId, "fees_charges");
    console.log("[smoke] 7/12 POST /v1/transactions/transfer + fee split -> OK");

    // 8. Directory lookup (public-safe) + reciprocal contact link
    const lookup = await apiJson(
      apiBaseUrl,
      "GET",
      `/v1/directory/lookup?q=${encodeURIComponent(shortCodeB)}`,
      sessionA.jwt,
    );
    assert.equal(lookup.status, 200);
    const foundUser = lookup.json.user as Record<string, unknown>;
    assert.equal(foundUser.uid, sessionB.uid);
    assert.equal("email" in foundUser, false);

    const link = await apiJson(apiBaseUrl, "POST", "/v1/contacts/link", sessionA.jwt, {
      targetUid: sessionB.uid,
      isPinned: true,
      roleTag: "Roommate",
    });
    assert.equal(link.status, 200);
    console.log("[smoke] 8/12 GET /v1/directory/lookup + POST /v1/contacts/link -> OK");

    // 9. Synced loan A -> B
    const loanId = `smoke_loan_${randomUUID()}`;
    const loanRes = await apiJson(apiBaseUrl, "POST", "/v1/loans", sessionA.jwt, {
      id: loanId,
      contactId: `c_${sessionB.uid}`,
      counterpartyUid: sessionB.uid,
      isLending: true,
      amountPaisa: 5000,
      walletId: "wallet_cash",
      note: "Rickshaw fare",
    });
    assert.equal(loanRes.status, 201);
    assert.equal((loanRes.json.wallet as Record<string, unknown>).balancePaisa, 101000);
    assert.equal((loanRes.json.transaction as Record<string, unknown>).countsTowardBudget, false);
    console.log("[smoke] 9/12 POST /v1/loans synced + Smart Wallet Coupling -> OK");

    // 10. Counterparty B resolves wallet_applied + double-resolve 409 check
    const resolveRes = await apiJson(
      apiBaseUrl,
      "POST",
      `/v1/loans/${loanId}/resolve`,
      sessionB.jwt,
      {
        resolution: "wallet_applied",
        targetWalletId: "wallet_cash",
      },
    );
    assert.equal(resolveRes.status, 200);
    assert.equal((resolveRes.json.wallet as Record<string, unknown>).balancePaisa, 25000);
    assert.equal((resolveRes.json.transaction as Record<string, unknown>).type, "loanIn");
    assert.equal((resolveRes.json.transaction as Record<string, unknown>).countsTowardBudget, false);

    const doubleRes = await apiJson(
      apiBaseUrl,
      "POST",
      `/v1/loans/${loanId}/resolve`,
      sessionB.jwt,
      {
        resolution: "wallet_applied",
        targetWalletId: "wallet_cash",
      },
    );
    assert.equal(doubleRes.status, 409);
    console.log("[smoke] 10/12 POST /v1/loans/:id/resolve + double-resolve 409 -> OK");

    // 11. Soft-delete loan + verify both wallets reversed cleanly
    const delRes = await apiJson(
      apiBaseUrl,
      "POST",
      `/v1/loans/${loanId}/delete`,
      sessionA.jwt,
      { isSharedSynced: true },
    );
    assert.equal(delRes.status, 200);
    assert.equal((delRes.json.loan as Record<string, unknown>).isDeleted, true);

    const bootAAfter = await apiJson(apiBaseUrl, "GET", "/v1/bootstrap", sessionA.jwt);
    const bootBAfter = await apiJson(apiBaseUrl, "GET", "/v1/bootstrap", sessionB.jwt);
    const cashA = (bootAAfter.json.wallets as Array<Record<string, unknown>>).find(
      (w) => w.id === "wallet_cash",
    );
    const cashB = (bootBAfter.json.wallets as Array<Record<string, unknown>>).find(
      (w) => w.id === "wallet_cash",
    );
    assert.equal(cashA?.balancePaisa, 106000);
    assert.equal(cashB?.balancePaisa, 20000);
    console.log("[smoke] 11/12 POST /v1/loans/:id/delete soft-delete + dual wallet reversal -> OK");

    // 12. Sign out both users
    await signOut(authBaseUrl, origin, sessionA);
    await signOut(authBaseUrl, origin, sessionB);
    console.log("[smoke] 12/12 POST /sign-out for both users -> OK");
  } finally {
    // ALWAYS clean up disposable smoke-test users from neon_auth."user" and verify 0 residual rows!
    const client = new pg.Client({ connectionString: dbUrlUnpooled });
    await client.connect();
    try {
      await client.query(
        `DELETE FROM neon_auth."user" WHERE email IN ($1, $2)`,
        [emailA, emailB],
      );

      const uids = [sessionA?.uid, sessionB?.uid].filter(
        (u): u is string => Boolean(u),
      );
      if (uids.length > 0) {
        const checks: Array<{ table: string; sql: string }> = [
          { table: "user_profiles", sql: "SELECT count(*)::int AS c FROM public.user_profiles WHERE uid = ANY($1::uuid[])" },
          { table: "wallets", sql: "SELECT count(*)::int AS c FROM public.wallets WHERE owner_uid = ANY($1::uuid[])" },
          { table: "wallet_transactions", sql: "SELECT count(*)::int AS c FROM public.wallet_transactions WHERE owner_uid = ANY($1::uuid[])" },
          { table: "budget_plans", sql: "SELECT count(*)::int AS c FROM public.budget_plans WHERE owner_uid = ANY($1::uuid[])" },
          { table: "connections", sql: "SELECT count(*)::int AS c FROM public.connections WHERE user_a_uid = ANY($1::uuid[]) OR user_b_uid = ANY($1::uuid[])" },
          { table: "contacts", sql: "SELECT count(*)::int AS c FROM public.contacts WHERE owner_uid = ANY($1::uuid[]) OR linked_uid = ANY($1::uuid[])" },
          { table: "shared_loans", sql: "SELECT count(*)::int AS c FROM public.shared_loans WHERE participant_a_uid = ANY($1::uuid[]) OR participant_b_uid = ANY($1::uuid[])" },
          { table: "local_loans", sql: "SELECT count(*)::int AS c FROM public.local_loans WHERE owner_uid = ANY($1::uuid[])" },
        ];
        for (const chk of checks) {
          const r = await client.query<{ c: number }>(chk.sql, [uids]);
          assert.equal(
            r.rows[0]?.c ?? -1,
            0,
            `Expected 0 residual rows in ${chk.table} after cascade delete`,
          );
        }
        console.log("[smoke] Cleanup verified: 0 residual rows across all 8 public tables.");
      }
    } finally {
      await client.end();
    }
  }
}

await runLiveSmoke();
