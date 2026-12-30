import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { createApp } from "../src/app";
import type { AuthPrincipal } from "../src/auth";
import { FakePgPool } from "./fake_pg_pool";

const UID_A = "11111111-1111-4111-8111-111111111111";
const UID_B = "22222222-2222-4222-8222-222222222222";
const UID_C = "33333333-3333-4333-8333-333333333333";

const USERS: Record<string, AuthPrincipal> = {
  "token-a": { uid: UID_A, email: "rafi@hostel.edu", name: "Rafi" },
  "token-b": { uid: UID_B, email: "nabil@hostel.edu", name: "Nabil" },
  "token-c": { uid: UID_C, email: "tanvir@hostel.edu", name: "Tanvir" },
};

function makeTestHarness() {
  const pool = new FakePgPool();
  pool.seedAuthUser({ id: UID_A, name: "Rafi", email: "rafi@hostel.edu", image: null });
  pool.seedAuthUser({ id: UID_B, name: "Nabil", email: "nabil@hostel.edu", image: null });
  pool.seedAuthUser({ id: UID_C, name: "Tanvir", email: "tanvir@hostel.edu", image: null });

  const app = createApp({
    pool,
    verifyToken: async (token) => USERS[token] ?? null,
  });

  async function req(
    method: string,
    path: string,
    token?: string,
    body?: unknown,
  ) {
    const headers: Record<string, string> = {};
    if (token) headers.Authorization = `Bearer ${token}`;
    if (body !== undefined) headers["Content-Type"] = "application/json";
    const res = await app.request(path, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const json = (await res.json()) as Record<string, unknown>;
    return { status: res.status, headers: res.headers, json };
  }

  return { pool, app, req };
}

describe("HisabMate Hono API — All 18 Endpoints & Invariants", () => {
  it("serves public /health and enforces 401 with CORS on all /v1 routes", async () => {
    const { req } = makeTestHarness();
    const health = await req("GET", "/health");
    assert.equal(health.status, 200);
    assert.deepEqual(health.json, { ok: true, service: "hisabmate-api" });
    assert.equal(health.headers.get("access-control-allow-origin"), "*");

    const unauth = await req("GET", "/v1/bootstrap");
    assert.equal(unauth.status, 401);
    assert.equal(unauth.headers.get("access-control-allow-origin"), "*");

    const badToken = await req("POST", "/v1/wallets", "invalid-token", {});
    assert.equal(badToken.status, 401);
  });

  it("bootstraps new user idempotently and rejects deleted neon_auth user with 401", async () => {
    const { pool, req } = makeTestHarness();

    const first = await req("GET", "/v1/bootstrap", "token-a");
    assert.equal(first.status, 200);
    const user = first.json.user as Record<string, unknown>;
    assert.equal(user.uid, UID_A);
    assert.equal(user.onboardingCompleted, false);
    assert.match(String(user.shortCode), /^HM[A-Z2-9]{4}$/);

    const wallets = first.json.wallets as Array<Record<string, unknown>>;
    assert.deepEqual(
      wallets.map((w) => w.id),
      ["wallet_cash", "wallet_bkash", "wallet_nagad"],
    );
    for (const w of wallets) {
      assert.equal(typeof w.balancePaisa, "number");
      assert.equal(w.balancePaisa, 0);
    }

    const budgets = first.json.budgetPlans as Array<Record<string, unknown>>;
    assert.equal(budgets.length, 1);
    assert.match(String(budgets[0].cycleKey), /^\d{4}-\d{2}-\d{2}$/);
    assert.equal(budgets[0].totalLimitPaisa, 0);

    // Repeat bootstrap is idempotent and preserves shortCode
    const second = await req("GET", "/v1/bootstrap", "token-a");
    assert.equal(second.status, 200);
    assert.equal(
      (second.json.user as Record<string, unknown>).shortCode,
      user.shortCode,
    );

    // Deleted neon_auth user -> 401
    pool.deleteAuthUser(UID_C);
    const deletedRes = await req("GET", "/v1/bootstrap", "token-c");
    assert.equal(deletedRes.status, 401);
  });

  it("completes atomic /v1/me/setup (0 balance + ARGB32 custom wallet + budget, zero fake income txs) and /v1/me/profile", async () => {
    const { pool, req } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");

    const setup = await req("POST", "/v1/me/setup", "token-a", {
      displayName: "Rafi Room 304",
      phoneNormalized: "+880 1711-001122",
      bkashNumber: "8801711001122",
      nagadNumber: "01812-345678",
      defaultWalletId: "wallet_bkash",
      budgetCycleStartDay: 5,
      nightlyReminderEnabled: true,
      nightlyReminderHour: 22,
      nightlyReminderMinute: 15,
      wallets: [
        { id: "wallet_cash", name: "Hand Cash", type: "handCash", balancePaisa: 0, isDefault: false, isArchived: false },
        { id: "wallet_bkash", name: "bKash", type: "bkash", balancePaisa: 150000, accountNumber: "01711001122", isDefault: true, isArchived: false },
        { id: "wallet_nagad", name: "Nagad", type: "nagad", balancePaisa: 50000, isDefault: false, isArchived: false },
        { id: "wallet_rocket", name: "Rocket", type: "custom", balancePaisa: 25000, customColorValue: 0xff6366f1, isDefault: false, isArchived: false },
      ],
      budgetPlan: {
        cycleKey: "2026-12-05",
        totalLimitPaisa: 600000,
        startDate: "2026-12-05T00:00:00.000Z",
        endDate: "2027-01-04T23:59:59.000Z",
        categoryLimitsPaisa: { meal_dining: 350000, tong_snacks: 80000 },
      },
    });
    assert.equal(setup.status, 200);
    const setupUser = setup.json.user as Record<string, unknown>;
    assert.equal(setupUser.onboardingCompleted, true);
    assert.equal(setupUser.phoneNormalized, "01711001122");
    assert.equal(setupUser.bkashNumber, "01711001122");
    assert.equal(setupUser.nagadNumber, "01812345678");
    assert.equal(setupUser.defaultWalletId, "wallet_bkash");

    const wallets = setup.json.wallets as Array<Record<string, unknown>>;
    assert.equal(wallets.length, 4);
    assert.equal(wallets.find((w) => w.id === "wallet_bkash")?.isDefault, true);
    assert.equal(wallets.find((w) => w.id === "wallet_cash")?.isDefault, false);
    assert.equal(wallets.find((w) => w.id === "wallet_rocket")?.customColorValue, 0xff6366f1);

    // Zero fake income transactions created by setup!
    assert.equal(pool.state.walletTransactions.length, 0);

    // PATCH /v1/me/profile partial update & default wallet sync
    const patch = await req("PATCH", "/v1/me/profile", "token-a", {
      displayName: "Rafi Updated",
      defaultWalletId: "wallet_cash",
    });
    assert.equal(patch.status, 200);
    assert.equal((patch.json.user as Record<string, unknown>).displayName, "Rafi Updated");
    assert.equal((patch.json.user as Record<string, unknown>).defaultWalletId, "wallet_cash");
  });

  it("handles wallets CRUD and atomic expense/income/transfer with Smart Wallet Coupling, idempotency, 409 cross-user guard, and overdrafts", async () => {
    const { req } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");
    await req("GET", "/v1/bootstrap", "token-b");

    // PUT /v1/wallets/initial
    const init = await req("PUT", "/v1/wallets/initial", "token-a", {
      wallets: [
        { id: "wallet_cash", name: "Hand Cash", type: "handCash", balancePaisa: 10000, isDefault: true, isArchived: false },
        { id: "wallet_bkash", name: "bKash", type: "bkash", balancePaisa: 50000, isDefault: false, isArchived: false },
      ],
    });
    assert.equal(init.status, 200);

    // POST /v1/wallets (initialBalancePaisa -> returns balancePaisa, idempotent)
    const custom1 = await req("POST", "/v1/wallets", "token-a", {
      id: "wallet_city",
      name: "City Bank",
      initialBalancePaisa: 20000,
      customColorValue: 0xff10b981,
    });
    assert.equal(custom1.status, 201);
    assert.equal((custom1.json.wallet as Record<string, unknown>).balancePaisa, 20000);
    assert.equal((custom1.json.wallet as Record<string, unknown>).customColorValue, 0xff10b981);

    const customRetry = await req("POST", "/v1/wallets", "token-a", {
      id: "wallet_city",
      name: "City Bank",
      initialBalancePaisa: 99999,
    });
    assert.equal(customRetry.status, 200);
    assert.equal((customRetry.json.wallet as Record<string, unknown>).balancePaisa, 20000);

    // POST /v1/transactions/expense (countsTowardBudget = true, overdraft allowed!)
    const exp1 = await req("POST", "/v1/transactions/expense", "token-a", {
      id: "tx_exp_1",
      walletId: "wallet_cash",
      amountPaisa: 12000, // 10000 - 12000 = -2000 (overdraft allowed)
      categoryId: "tong_snacks",
      note: "Tong tea & biscuit",
      occurredAt: "2026-12-10T10:00:00.000Z",
    });
    assert.equal(exp1.status, 201);
    assert.equal((exp1.json.transaction as Record<string, unknown>).countsTowardBudget, true);
    assert.equal((exp1.json.wallet as Record<string, unknown>).balancePaisa, -2000);

    // Idempotent retry: MUST NOT double-debit!
    const expRetry = await req("POST", "/v1/transactions/expense", "token-a", {
      id: "tx_exp_1",
      walletId: "wallet_cash",
      amountPaisa: 12000,
      categoryId: "tong_snacks",
      note: "Tong tea & biscuit",
      occurredAt: "2026-12-10T10:00:00.000Z",
    });
    assert.equal(expRetry.status, 200);
    assert.equal((expRetry.json.wallet as Record<string, unknown>).balancePaisa, -2000);

    // Cross-user ID spoof -> 409 Conflict (zero data leak!)
    const expSpoof = await req("POST", "/v1/transactions/expense", "token-b", {
      id: "tx_exp_1",
      walletId: "wallet_cash",
      amountPaisa: 1000,
      categoryId: "other",
      note: "Spoof",
    });
    assert.equal(expSpoof.status, 409);

    // Missing wallet -> rollback & 404 (subsequent retry with valid wallet succeeds!)
    const expMissing = await req("POST", "/v1/transactions/expense", "token-a", {
      id: "tx_exp_missing",
      walletId: "wallet_nonexistent",
      amountPaisa: 500,
      categoryId: "other",
      note: "Rollback check",
    });
    assert.equal(expMissing.status, 404);

    // POST /v1/transactions/income (countsTowardBudget = false)
    const inc1 = await req("POST", "/v1/transactions/income", "token-a", {
      id: "tx_inc_1",
      walletId: "wallet_cash",
      amountPaisa: 5000, // -2000 + 5000 = 3000
      note: "Allowance",
      occurredAt: "2026-12-10T11:00:00.000Z",
    });
    assert.equal(inc1.status, 201);
    assert.equal((inc1.json.transaction as Record<string, unknown>).countsTowardBudget, false);
    assert.equal((inc1.json.wallet as Record<string, unknown>).balancePaisa, 3000);

    // POST /v1/transactions/transfer (Cash-Out ৳300 from bKash -> Hand Cash with ৳5.55 fee)
    const xfer = await req("POST", "/v1/transactions/transfer", "token-a", {
      id: "tx_xfer_1",
      feeTxId: "tx_xfer_1_fee",
      fromWalletId: "wallet_bkash",
      toWalletId: "wallet_cash",
      transferAmountPaisa: 30000,
      feePaisa: 555,
      note: "bKash Cash-Out",
      occurredAt: "2026-12-10T12:00:00.000Z",
    });
    assert.equal(xfer.status, 201);
    const txs = xfer.json.transactions as Array<Record<string, unknown>>;
    assert.equal(txs.length, 2);
    assert.equal(txs[0].type, "transfer");
    assert.equal(txs[0].countsTowardBudget, false);
    assert.equal(txs[1].type, "transferFee");
    assert.equal(txs[1].categoryId, "fees_charges");
    assert.equal(txs[1].countsTowardBudget, true);
    assert.equal((xfer.json.fromWallet as Record<string, unknown>).balancePaisa, 50000 - 30555);
    assert.equal((xfer.json.toWallet as Record<string, unknown>).balancePaisa, 3000 + 30000);

    // Transfer idempotent retry -> no double debit
    const xferRetry = await req("POST", "/v1/transactions/transfer", "token-a", {
      id: "tx_xfer_1",
      feeTxId: "tx_xfer_1_fee",
      fromWalletId: "wallet_bkash",
      toWalletId: "wallet_cash",
      transferAmountPaisa: 30000,
      feePaisa: 555,
      note: "bKash Cash-Out",
    });
    assert.equal(xferRetry.status, 200);
    assert.equal((xferRetry.json.fromWallet as Record<string, unknown>).balancePaisa, 19445);
    assert.equal((xferRetry.json.toWallet as Record<string, unknown>).balancePaisa, 33000);

    // Invalid transfer (same wallet) -> 400
    const badXfer = await req("POST", "/v1/transactions/transfer", "token-a", {
      id: "tx_xfer_bad",
      fromWalletId: "wallet_cash",
      toWalletId: "wallet_cash",
      transferAmountPaisa: 1000,
      feePaisa: 0,
    });
    assert.equal(badXfer.status, 400);
  });

  it("supports public-safe directory lookup, offline contacts, reciprocal link, and pinning", async () => {
    const { req } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");
    const bootB = await req("GET", "/v1/bootstrap", "token-b");
    const codeB = String((bootB.json.user as Record<string, unknown>).shortCode);
    await req("PATCH", "/v1/me/profile", "token-b", {
      phoneNormalized: "+8801911223344",
      bkashNumber: "01911223344",
    });

    // Lookup by lowercase shortCode
    const byCode = await req("GET", `/v1/directory/lookup?q=${codeB.toLowerCase()}`, "token-a");
    assert.equal(byCode.status, 200);
    const dirUser = byCode.json.user as Record<string, unknown>;
    assert.equal(dirUser.uid, UID_B);
    assert.equal("email" in dirUser, false);
    assert.equal("defaultWalletId" in dirUser, false);

    // Lookup by BD phone with +880 prefix
    const byPhone = await req("GET", "/v1/directory/lookup?q=%2B8801911223344", "token-a");
    assert.equal(byPhone.status, 200);
    assert.equal((byPhone.json.user as Record<string, unknown>).uid, UID_B);

    // Offline contact
    const offline = await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_tong_mama",
      displayName: "Tong Mama",
      phoneNormalized: "+8801700000001",
      isPinned: true,
    });
    assert.equal(offline.status, 201);
    assert.equal((offline.json.contact as Record<string, unknown>).linkedUid, null);
    assert.equal((offline.json.contact as Record<string, unknown>).phoneNormalized, "01700000001");

    // Self-link rejected -> 400
    const selfLink = await req("POST", "/v1/contacts/link", "token-a", {
      targetUid: UID_A,
      isPinned: true,
    });
    assert.equal(selfLink.status, 400);

    // Missing target -> 404
    const missingLink = await req("POST", "/v1/contacts/link", "token-a", {
      targetUid: "99999999-9999-4999-8999-999999999999",
      isPinned: false,
    });
    assert.equal(missingLink.status, 404);

    // Valid link -> creates connection + reciprocal contact for User B!
    const link = await req("POST", "/v1/contacts/link", "token-a", {
      targetUid: UID_B,
      isPinned: true,
      roleTag: "Roommate",
    });
    assert.equal(link.status, 200);
    assert.equal(link.json.connectionId, `${UID_A}_${UID_B}`);
    assert.equal((link.json.contact as Record<string, unknown>).linkedUid, UID_B);

    const bootBAfter = await req("GET", "/v1/bootstrap", "token-b");
    const contactsB = bootBAfter.json.contacts as Array<Record<string, unknown>>;
    assert.equal(contactsB.length, 1);
    assert.equal(contactsB[0].linkedUid, UID_A);
    assert.equal(contactsB[0].connectionId, `${UID_A}_${UID_B}`);

    // Pin toggle + owner scoping
    const unpin = await req("PATCH", `/v1/contacts/c_${UID_B}/pin`, "token-a", {
      isPinned: false,
    });
    assert.equal(unpin.status, 200);
    assert.equal((unpin.json.contact as Record<string, unknown>).isPinned, false);

    const otherPin = await req("PATCH", "/v1/contacts/c_tong_mama/pin", "token-b", {
      isPinned: false,
    });
    assert.equal(otherPin.status, 404);
  });

  it("enforces all 4 counterparty resolution wallet directions, expense_logged paid_on_credit, dismissed, double-resolve 409, dispute, and idempotent soft-delete reversal", async () => {
    const { pool, req } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");
    await req("GET", "/v1/bootstrap", "token-b");
    await req("GET", "/v1/bootstrap", "token-c");

    // Give A & B starting cash balances
    await req("PUT", "/v1/wallets/initial", "token-a", {
      wallets: [{ id: "wallet_cash", name: "Hand Cash", type: "handCash", balancePaisa: 100000, isDefault: true, isArchived: false }],
    });
    await req("PUT", "/v1/wallets/initial", "token-b", {
      wallets: [{ id: "wallet_cash", name: "Hand Cash", type: "handCash", balancePaisa: 100000, isDefault: true, isArchived: false }],
    });

    // CASE 1: A lends ৳50 (5000) to B -> B resolves wallet_applied as borrower -> +5000 loanIn
    const loan1 = await req("POST", "/v1/loans", "token-a", {
      id: "loan_case_1",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      isLending: true,
      amountPaisa: 5000,
      walletId: "wallet_cash",
      note: "Rickshaw",
      occurredAt: "2026-12-11T10:00:00.000Z",
    });
    assert.equal(loan1.status, 201);
    assert.equal((loan1.json.wallet as Record<string, unknown>).balancePaisa, 95000);
    assert.equal((loan1.json.transaction as Record<string, unknown>).countsTowardBudget, false);
    assert.equal((loan1.json.loan as Record<string, unknown>).counterpartyResolution, "pending");

    // Duplicate loan retry -> idempotent 200, no double wallet debit!
    const loan1Retry = await req("POST", "/v1/loans", "token-a", {
      id: "loan_case_1",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      isLending: true,
      amountPaisa: 5000,
      walletId: "wallet_cash",
    });
    assert.equal(loan1Retry.status, 200);
    assert.equal((loan1Retry.json.wallet as Record<string, unknown>).balancePaisa, 95000);

    // Cross-user loan ID spoof -> 409
    const loanSpoof = await req("POST", "/v1/loans", "token-c", {
      id: "loan_case_1",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      isLending: true,
      amountPaisa: 1000,
    });
    assert.equal(loanSpoof.status, 409);

    // Creator A cannot resolve -> 403
    const creatorResolve = await req("POST", "/v1/loans/loan_case_1/resolve", "token-a", {
      resolution: "dismissed",
    });
    assert.equal(creatorResolve.status, 403);

    // Missing wallet rolls back counterparty_resolution back to 'pending' + 404
    const missingWalRes = await req("POST", "/v1/loans/loan_case_1/resolve", "token-b", {
      resolution: "wallet_applied",
      targetWalletId: "wallet_missing",
    });
    assert.equal(missingWalRes.status, 404);

    // Now B resolves validly -> +5000 (105000), loanIn, countsTowardBudget=false
    const res1 = await req("POST", "/v1/loans/loan_case_1/resolve", "token-b", {
      resolution: "wallet_applied",
      targetWalletId: "wallet_cash",
      txId: "tx_res_case_1",
    });
    assert.equal(res1.status, 200);
    assert.equal((res1.json.wallet as Record<string, unknown>).balancePaisa, 105000);
    assert.equal((res1.json.transaction as Record<string, unknown>).type, "loanIn");
    assert.equal((res1.json.transaction as Record<string, unknown>).countsTowardBudget, false);

    // Double-resolve without matching txId -> 409 Conflict!
    const doubleRes = await req("POST", "/v1/loans/loan_case_1/resolve", "token-b", {
      resolution: "wallet_applied",
      targetWalletId: "wallet_cash",
    });
    assert.equal(doubleRes.status, 409);

    // Offline retry with exact matching txId -> idempotent 200, no double credit!
    const retryRes = await req("POST", "/v1/loans/loan_case_1/resolve", "token-b", {
      resolution: "wallet_applied",
      targetWalletId: "wallet_cash",
      txId: "tx_res_case_1",
    });
    assert.equal(retryRes.status, 200);
    assert.equal((retryRes.json.wallet as Record<string, unknown>).balancePaisa, 105000);

    // CASE 2: A borrows ৳30 (3000) from B -> B resolves wallet_applied as lender -> -3000 loanOut
    await req("POST", "/v1/loans", "token-a", {
      id: "loan_case_2",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      isLending: false,
      amountPaisa: 3000,
      walletId: "wallet_cash",
    });
    const res2 = await req("POST", "/v1/loans/loan_case_2/resolve", "token-b", {
      resolution: "wallet_applied",
      targetWalletId: "wallet_cash",
    });
    assert.equal(res2.status, 200);
    assert.equal((res2.json.wallet as Record<string, unknown>).balancePaisa, 102000);
    assert.equal((res2.json.transaction as Record<string, unknown>).type, "loanOut");
    assert.equal((res2.json.transaction as Record<string, unknown>).countsTowardBudget, false);

    // CASE 3: A pays back B ৳20 (2000) -> isReceiving=false -> B resolves wallet_applied as lender -> +2000 repaymentIn
    const repay3 = await req("POST", "/v1/loans/repay", "token-a", {
      id: "repay_case_3",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      isReceiving: false,
      isFullSettlement: false,
      amountPaisa: 2000,
      walletId: "wallet_cash",
    });
    assert.equal(repay3.status, 201);
    assert.equal((repay3.json.transaction as Record<string, unknown>).type, "repaymentOut");
    assert.equal((repay3.json.transaction as Record<string, unknown>).countsTowardBudget, false);
    const res3 = await req("POST", "/v1/loans/repay_case_3/resolve", "token-b", {
      resolution: "wallet_applied",
      targetWalletId: "wallet_cash",
    });
    assert.equal(res3.status, 200);
    assert.equal((res3.json.wallet as Record<string, unknown>).balancePaisa, 104000);
    assert.equal((res3.json.transaction as Record<string, unknown>).type, "repaymentIn");

    // CASE 4: A receives settlement ৳10 (1000) from B (using currentUserPaidBack=false fallback!) -> B resolves wallet_applied as borrower -> -1000 repaymentOut
    const repay4 = await req("POST", "/v1/loans/repay", "token-a", {
      id: "repay_case_4",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      currentUserPaidBack: false,
      isFullSettlement: true,
      amountPaisa: 1000,
      walletId: "wallet_cash",
    });
    assert.equal(repay4.status, 201);
    assert.equal((repay4.json.loan as Record<string, unknown>).entryType, "settlement");
    assert.equal((repay4.json.transaction as Record<string, unknown>).type, "repaymentIn");
    const res4 = await req("POST", "/v1/loans/repay_case_4/resolve", "token-b", {
      resolution: "wallet_applied",
      targetWalletId: "wallet_cash",
    });
    assert.equal(res4.status, 200);
    assert.equal((res4.json.wallet as Record<string, unknown>).balancePaisa, 103000);
    assert.equal((res4.json.transaction as Record<string, unknown>).type, "repaymentOut");

    // expense_logged -> paid_on_credit, countsTowardBudget = true, B's wallet untouched (still 103000)!
    await req("POST", "/v1/loans", "token-a", {
      id: "loan_expense_log",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      isLending: true,
      amountPaisa: 4000,
      note: "Tong tea",
    });
    const resExp = await req("POST", "/v1/loans/loan_expense_log/resolve", "token-b", {
      resolution: "expense_logged",
      expenseCategoryId: "tong_snacks",
    });
    assert.equal(resExp.status, 200);
    assert.equal(resExp.json.wallet, undefined);
    const expTx = resExp.json.transaction as Record<string, unknown>;
    assert.equal(expTx.type, "expense");
    assert.equal(expTx.walletId, "paid_on_credit");
    assert.equal(expTx.categoryId, "tong_snacks");
    assert.equal(expTx.countsTowardBudget, true);

    // dismissed -> no tx, no wallet change
    await req("POST", "/v1/loans", "token-a", {
      id: "loan_dismiss",
      contactId: `c_${UID_B}`,
      counterpartyUid: UID_B,
      isLending: true,
      amountPaisa: 1500,
    });
    const resDis = await req("POST", "/v1/loans/loan_dismiss/resolve", "token-b", {
      resolution: "dismissed",
    });
    assert.equal(resDis.status, 200);
    assert.equal(resDis.json.transaction, undefined);

    // Dispute: participant succeeds, third-party C fails 403
    const dispC = await req("POST", "/v1/loans/loan_case_1/dispute", "token-c", {
      reason: "Unauthorized",
      isSharedSynced: true,
    });
    assert.equal(dispC.status, 403);
    const dispB = await req("POST", "/v1/loans/loan_case_1/dispute", "token-b", {
      reason: "Amount was 40 not 50",
      isSharedSynced: true,
    });
    assert.equal(dispB.status, 200);
    assert.equal((dispB.json.loan as Record<string, unknown>).isDisputed, true);

    // Soft-delete loan_case_1 (A had -5000 loanOut, B had +5000 loanIn)
    // Current balances before delete:
    // A: 100000 - 5000 (case1) + 3000 (case2) - 2000 (case3) + 1000 (case4) = 97000
    // B: 103000
    const del1 = await req("POST", "/v1/loans/loan_case_1/delete", "token-a", {
      isSharedSynced: true,
    });
    assert.equal(del1.status, 200);
    assert.equal((del1.json.loan as Record<string, unknown>).isDeleted, true);
    // Row MUST still exist in shared_loans (never hard-deleted!)
    assert.equal(
      pool.state.sharedLoans.some((l) => l.id === "loan_case_1" && l.is_deleted === true),
      true,
    );
    // Both A (+5000 -> 102000) and B (-5000 -> 98000) reversed!
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_A && w.id === "wallet_cash")?.balance_paisa,
      "102000",
    );
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_B && w.id === "wallet_cash")?.balance_paisa,
      "98000",
    );
    // Linked wallet_transactions for loan_case_1 deleted
    assert.equal(
      pool.state.walletTransactions.some((t) => t.linked_loan_entry_id === "loan_case_1"),
      false,
    );

    // Second soft-delete MUST be idempotent (NO double reversal!)
    const del1Repeat = await req("POST", "/v1/loans/loan_case_1/delete", "token-a", {
      isSharedSynced: true,
    });
    assert.equal(del1Repeat.status, 200);
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_A && w.id === "wallet_cash")?.balance_paisa,
      "102000",
    );
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_B && w.id === "wallet_cash")?.balance_paisa,
      "98000",
    );

    // Local loan + soft delete reversal
    await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_mama",
      displayName: "Tong Mama",
      isPinned: false,
    });
    const localLoan = await req("POST", "/v1/loans", "token-a", {
      id: "local_loan_1",
      contactId: "c_mama",
      isLending: true,
      amountPaisa: 2000,
      walletId: "wallet_cash",
      note: "Baki",
    });
    assert.equal(localLoan.status, 201);
    assert.equal((localLoan.json.wallet as Record<string, unknown>).balancePaisa, 100000);
    assert.equal((localLoan.json.loan as Record<string, unknown>).isSharedSynced, false);

    const localDel = await req("POST", "/v1/loans/local_loan_1/delete", "token-a", {
      isSharedSynced: false,
    });
    assert.equal(localDel.status, 200);
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_A && w.id === "wallet_cash")?.balance_paisa,
      "102000",
    );
  });

  it("upserts monthly budgets via PUT /v1/budgets/:cycleKey and rejects invalid input", async () => {
    const { req } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");

    const ok = await req("PUT", "/v1/budgets/2026-12-01", "token-a", {
      totalLimitPaisa: 750000,
      startDate: "2026-12-01T00:00:00.000Z",
      endDate: "2026-12-31T23:59:59.000Z",
      categoryLimitsPaisa: { meal_dining: 400000, transport: 50000 },
    });
    assert.equal(ok.status, 200);
    const plan = ok.json.budgetPlan as Record<string, unknown>;
    assert.equal(plan.cycleKey, "2026-12-01");
    assert.equal(plan.totalLimitPaisa, 750000);
    assert.deepEqual(plan.categoryLimitsPaisa, { meal_dining: 400000, transport: 50000 });

    const badFloat = await req("PUT", "/v1/budgets/2026-12-01", "token-a", {
      totalLimitPaisa: 12.5,
      startDate: "2026-12-01T00:00:00.000Z",
      endDate: "2026-12-31T23:59:59.000Z",
      categoryLimitsPaisa: {},
    });
    assert.equal(badFloat.status, 400);

    const badDates = await req("PUT", "/v1/budgets/2026-12-01", "token-a", {
      totalLimitPaisa: 1000,
      startDate: "2026-12-31T00:00:00.000Z",
      endDate: "2026-12-01T00:00:00.000Z",
      categoryLimitsPaisa: {},
    });
    assert.equal(badDates.status, 400);
  });

  it("rolls back atomically with 409 on same-user child feeTxId / txId collisions", async () => {
    const { req, pool } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");
    await req("PUT", "/v1/wallets/initial", "token-a", {
      wallets: [
        { id: "wallet_cash", name: "Hand Cash", type: "handCash", balancePaisa: 50000, isDefault: true },
        { id: "wallet_bkash", name: "bKash", type: "bkash", balancePaisa: 100000, isDefault: false },
      ],
    });
    await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_tong",
      displayName: "Tong Mama",
      isPinned: true,
    });

    // Seed an existing transaction owned by UID_A
    const seedExp = await req("POST", "/v1/transactions/expense", "token-a", {
      id: "tx_existing_same_user",
      walletId: "wallet_cash",
      amountPaisa: 5000,
      categoryId: "tong_snacks",
      note: "Tea",
    });
    assert.equal(seedExp.status, 201);
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_A && w.id === "wallet_cash")?.balance_paisa,
      "45000",
    );

    // New transfer with colliding same-user feeTxId -> 409 and BOTH wallets unchanged
    const badTransfer = await req("POST", "/v1/transactions/transfer", "token-a", {
      id: "tx_brand_new_transfer",
      feeTxId: "tx_existing_same_user",
      fromWalletId: "wallet_bkash",
      toWalletId: "wallet_cash",
      transferAmountPaisa: 10000,
      feePaisa: 185,
      note: "Cash out",
    });
    assert.equal(badTransfer.status, 409);
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_A && w.id === "wallet_bkash")?.balance_paisa,
      "100000",
    );
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_A && w.id === "wallet_cash")?.balance_paisa,
      "45000",
    );
    assert.equal(
      pool.state.walletTransactions.some((t) => t.id === "tx_brand_new_transfer"),
      false,
    );

    // New loan with colliding same-user txId -> 409 and wallet + local_loans rolled back
    const badLoan = await req("POST", "/v1/loans", "token-a", {
      id: "loan_brand_new_collision",
      txId: "tx_existing_same_user",
      contactId: "c_tong",
      isLending: true,
      amountPaisa: 2000,
      walletId: "wallet_cash",
      note: "Should rollback",
    });
    assert.equal(badLoan.status, 409);
    assert.equal(
      pool.state.wallets.find((w) => w.owner_uid === UID_A && w.id === "wallet_cash")?.balance_paisa,
      "45000",
    );
    assert.equal(
      pool.state.localLoans.some((l) => l.id === "loan_brand_new_collision"),
      false,
    );
  });

  it("cascades all user data on DELETE /v1/me and rejects subsequent bootstrap with 401", async () => {
    const { req, pool } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");
    await req("GET", "/v1/bootstrap", "token-b");

    // Seed wallet tx, offline contact, local loan, linked contact, shared loan, and budget
    await req("POST", "/v1/transactions/income", "token-a", {
      id: "tx_del_income_a",
      walletId: "wallet_cash",
      amountPaisa: 50000,
      note: "Allowance",
    });
    await req("PUT", "/v1/budgets/2026-12-01", "token-a", {
      totalLimitPaisa: 600000,
      startDate: "2026-12-01T00:00:00.000Z",
      endDate: "2026-12-31T23:59:59.000Z",
      categoryLimitsPaisa: { tong_snacks: 50000 },
    });
    await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_del_mama",
      displayName: "Tong Mama",
      isPinned: false,
    });
    await req("POST", "/v1/loans", "token-a", {
      id: "loan_del_local",
      contactId: "c_del_mama",
      isLending: true,
      amountPaisa: 4000,
      walletId: "wallet_cash",
      note: "Tea",
    });
    await req("POST", "/v1/contacts/link", "token-a", {
      targetUid: UID_B,
      isPinned: true,
    });
    await req("POST", "/v1/loans", "token-a", {
      id: "loan_del_shared",
      counterpartyUid: UID_B,
      isLending: true,
      amountPaisa: 5000,
      walletId: "wallet_cash",
      note: "Shared tea",
    });

    const delRes = await req("DELETE", "/v1/me", "token-a");
    assert.equal(delRes.status, 200);
    assert.equal(delRes.json.deleted, true);
    assert.equal(delRes.json.uid, UID_A);

    assert.equal(pool.state.userProfiles.some((u) => u.uid === UID_A), false);
    assert.equal(pool.state.wallets.some((w) => w.owner_uid === UID_A), false);
    assert.equal(pool.state.walletTransactions.some((t) => t.owner_uid === UID_A), false);
    assert.equal(pool.state.contacts.some((c) => c.owner_uid === UID_A || c.linked_uid === UID_A), false);
    assert.equal(pool.state.sharedLoans.some((l) => l.participant_a_uid === UID_A || l.participant_b_uid === UID_A), false);
    assert.equal(pool.state.localLoans.some((l) => l.owner_uid === UID_A), false);
    assert.equal(pool.state.budgetPlans.some((b) => b.owner_uid === UID_A), false);

    // User B remains intact
    assert.equal(pool.state.userProfiles.some((u) => u.uid === UID_B), true);

    // Old JWT for deleted User A must now fail with 401
    const afterDel = await req("GET", "/v1/bootstrap", "token-a");
    assert.equal(afterDel.status, 401);
  });

  it("handles /auth/google/start -> /callback -> /poll with hashed token & one-time deletion", async () => {
    const { createHash } = await import("node:crypto");
    const { app } = makeTestHarness();
    const attemptId = "hm_oauth_0123456789abcdef01234567";
    const pollToken = "a".repeat(64);
    const pollTokenHash = createHash("sha256").update(pollToken).digest("hex");

    const startRes = await app.request("/auth/google/start", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ attemptId, pollTokenHash }),
    });
    assert.equal(startRes.status, 201);

    // Pending before callback
    const pendingRes = await app.request(
      `/auth/google/poll?attempt=${attemptId}`,
      { headers: { "X-Poll-Token": pollToken } },
    );
    assert.equal(pendingRes.status, 200);
    assert.deepEqual(await pendingRes.json(), { status: "pending" });

    // Wrong poll token is rejected with 403
    const badTokenRes = await app.request(
      `/auth/google/poll?attempt=${attemptId}`,
      { headers: { "X-Poll-Token": "b".repeat(64) } },
    );
    assert.equal(badTokenRes.status, 403);

    // Callback stores verifier and returns deep link HTML without leaking verifier in deep link
    const cbRes = await app.request(
      `/auth/google/callback?attempt=${attemptId}&neon_auth_session_verifier=ver_secret_123`,
    );
    assert.equal(cbRes.status, 200);
    const html = await cbRes.text();
    assert.match(html, /hisabmate:\/\/auth\/callback\?status=ok/);
    assert.doesNotMatch(html, /hisabmate:\/\/auth\/callback\?.*ver_secret_123/);

    // First poll returns verifier and consumes row
    const completeRes = await app.request(
      `/auth/google/poll?attempt=${attemptId}`,
      { headers: { "X-Poll-Token": pollToken } },
    );
    assert.equal(completeRes.status, 200);
    assert.deepEqual(await completeRes.json(), {
      status: "complete",
      verifier: "ver_secret_123",
    });

    // Second poll fails with 404 (one-time consumption)
    const replayRes = await app.request(
      `/auth/google/poll?attempt=${attemptId}`,
      { headers: { "X-Poll-Token": pollToken } },
    );
    assert.equal(replayRes.status, 404);
  });

  it("auto-adds and pins both roommates on /v1/contacts/link and refreshes live profile fields on bootstrap", async () => {
    const { req } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");
    await req("GET", "/v1/bootstrap", "token-b");

    // User A links User B (without specifying isPinned -> defaults to true)
    const linkRes = await req("POST", "/v1/contacts/link", "token-a", {
      targetUid: UID_B,
    });
    assert.equal(linkRes.status, 200);
    assert.equal((linkRes.json.contact as Record<string, unknown>).isPinned, true);

    // User A updates display name & bKash number
    const patchRes = await req("PATCH", "/v1/me/profile", "token-a", {
      displayName: "Alice Updated",
      bkashNumber: "01711223344",
    });
    assert.equal(patchRes.status, 200);

    // User B fetches bootstrap -> sees User A automatically pinned with LIVE profile metadata
    const bootB = await req("GET", "/v1/bootstrap", "token-b");
    assert.equal(bootB.status, 200);
    const contactsB = bootB.json.contacts as Array<Record<string, unknown>>;
    const aliceInB = contactsB.find((c) => c.linkedUid === UID_A);
    assert.ok(aliceInB, "User A should automatically appear in User B's contacts");
    assert.equal(aliceInB.isPinned, true);
    assert.equal(aliceInB.displayName, "Alice Updated");
    assert.equal(aliceInB.bkashNumber, "01711223344");
  });

  it("PATCH /v1/contacts/:id updates offline contacts, normalizes BD phones, clears nullable fields, and preserves synced profile fields", async () => {
    const { req } = makeTestHarness();
    await req("GET", "/v1/bootstrap", "token-a");
    await req("GET", "/v1/bootstrap", "token-b");

    // Create offline contact
    const createRes = await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_tong_edit",
      displayName: "Tong Mama",
      phoneNormalized: "+8801711000111",
      bkashNumber: "01711000222",
      roleTag: "Shop",
      isPinned: false,
    });
    assert.equal(createRes.status, 201);

    // Update offline contact with BD normalization and Nagad
    const editRes = await req("PATCH", "/v1/contacts/c_tong_edit", "token-a", {
      displayName: "Tong Mama Gate 2",
      phoneNormalized: "+8801811223344",
      bkashNumber: "",
      nagadNumber: "+8801911223344",
      roleTag: "Tong / Shop",
      isPinned: true,
    });
    assert.equal(editRes.status, 200);
    const updated = editRes.json.contact as Record<string, unknown>;
    assert.equal(updated.displayName, "Tong Mama Gate 2");
    assert.equal(updated.phoneNormalized, "01811223344");
    assert.equal(updated.bkashNumber, null);
    assert.equal(updated.nagadNumber, "01911223344");
    assert.equal(updated.roleTag, "Tong / Shop");
    assert.equal(updated.isPinned, true);

    // Clear optional fields explicitly to null
    const clearRes = await req("PATCH", "/v1/contacts/c_tong_edit", "token-a", {
      phoneNormalized: null,
      nagadNumber: null,
      roleTag: null,
    });
    assert.equal(clearRes.status, 200);
    const cleared = clearRes.json.contact as Record<string, unknown>;
    assert.equal(cleared.phoneNormalized, null);
    assert.equal(cleared.nagadNumber, null);
    assert.equal(cleared.roleTag, null);

    // Validation & authorization errors
    const badName = await req("PATCH", "/v1/contacts/c_tong_edit", "token-a", {
      displayName: "   ",
    });
    assert.equal(badName.status, 400);
    const nonOwner = await req("PATCH", "/v1/contacts/c_tong_edit", "token-b", {
      displayName: "Hijack",
    });
    assert.equal(nonOwner.status, 404);
    const missing = await req("PATCH", "/v1/contacts/does_not_exist", "token-a", {
      displayName: "Ghost",
    });
    assert.equal(missing.status, 404);

    // Synced contact: only roleTag & isPinned update; live profile fields stay intact
    const linkRes = await req("POST", "/v1/contacts/link", "token-a", {
      targetUid: UID_B,
      isPinned: true,
    });
    assert.equal(linkRes.status, 200);
    const syncedId = (linkRes.json.contact as Record<string, unknown>).id as string;
    const originalSyncedName = (linkRes.json.contact as Record<string, unknown>)
      .displayName as string;

    const syncedPatch = await req(
      "PATCH",
      `/v1/contacts/${encodeURIComponent(syncedId)}`,
      "token-a",
      {
        displayName: "Attempted Override",
        roleTag: "Room 402",
        isPinned: false,
      },
    );
    assert.equal(syncedPatch.status, 200);
    const patchedSynced = syncedPatch.json.contact as Record<string, unknown>;
    assert.equal(patchedSynced.displayName, originalSyncedName);
    assert.equal(patchedSynced.roleTag, "Room 402");
    assert.equal(patchedSynced.isPinned, false);

    // Survives subsequent bootstrap
    const bootA = await req("GET", "/v1/bootstrap", "token-a");
    const syncedAfterBoot = (
      bootA.json.contacts as Array<Record<string, unknown>>
    ).find((c) => c.id === syncedId);
    assert.ok(syncedAfterBoot);
    assert.equal(syncedAfterBoot.roleTag, "Room 402");
    assert.equal(syncedAfterBoot.isPinned, false);
    assert.equal(syncedAfterBoot.displayName, originalSyncedName);
  });

  it("DELETE /v1/contacts/:id enforces 409 unsettled/pending guard, cascades loans, and prevents bootstrap auto-heal", async () => {
    const { req } = makeTestHarness();
    const bootA0 = await req("GET", "/v1/bootstrap", "token-a");
    await req("GET", "/v1/bootstrap", "token-b");
    const walletIdA = (
      bootA0.json.wallets as Array<Record<string, unknown>>
    )[0].id as string;

    // 1. Offline contact with active unsettled loan -> 409 Conflict
    await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_offline_del",
      displayName: "Canteen Bhai",
    });
    const localLoanRes = await req("POST", "/v1/loans", "token-a", {
      id: "loan_local_1",
      contactId: "c_offline_del",
      isLending: true,
      amountPaisa: 5000,
      note: "Tea",
      walletId: walletIdA,
      occurredAt: "2026-04-01T10:00:00.000Z",
    });
    assert.equal(localLoanRes.status, 201);

    const blockedOffline = await req(
      "DELETE",
      "/v1/contacts/c_offline_del",
      "token-a",
    );
    assert.equal(blockedOffline.status, 409);

    // Non-owner delete -> 404
    const wrongOwner = await req(
      "DELETE",
      "/v1/contacts/c_offline_del",
      "token-b",
    );
    assert.equal(wrongOwner.status, 404);

    // Repay offline loan so net == 0
    const repayOffline = await req("POST", "/v1/loans/repay", "token-a", {
      id: "repay_local_1",
      contactId: "c_offline_del",
      isReceiving: true,
      isFullSettlement: true,
      amountPaisa: 5000,
      walletId: walletIdA,
      note: "Settled",
      occurredAt: "2026-04-01T12:00:00.000Z",
    });
    assert.equal(repayOffline.status, 201);

    const bootBeforeDel = await req("GET", "/v1/bootstrap", "token-a");
    const txCountBefore = (
      bootBeforeDel.json.transactions as Array<unknown>
    ).length;

    // Now delete succeeds, cascades local_loans, preserves wallet_transactions
    const delOffline = await req(
      "DELETE",
      "/v1/contacts/c_offline_del",
      "token-a",
    );
    assert.equal(delOffline.status, 200);
    assert.deepEqual(delOffline.json, { deleted: true, id: "c_offline_del" });

    // Repeat delete -> 404
    const repeatDel = await req(
      "DELETE",
      "/v1/contacts/c_offline_del",
      "token-a",
    );
    assert.equal(repeatDel.status, 404);

    const bootAfterOfflineDel = await req("GET", "/v1/bootstrap", "token-a");
    assert.equal(
      (bootAfterOfflineDel.json.contacts as Array<Record<string, unknown>>).some(
        (c) => c.id === "c_offline_del",
      ),
      false,
    );
    assert.equal(
      (bootAfterOfflineDel.json.localLoans as Array<Record<string, unknown>>).some(
        (l) => l.contactId === "c_offline_del",
      ),
      false,
    );
    assert.equal(
      (bootAfterOfflineDel.json.transactions as Array<unknown>).length,
      txCountBefore,
    );

    // 2. Synced contact: unsettled -> 409; settled with pending resolution -> 409 for counterparty; settled + resolved -> 200 + no bootstrap auto-heal
    const linkRes = await req("POST", "/v1/contacts/link", "token-a", {
      targetUid: UID_B,
    });
    const syncedIdA = (linkRes.json.contact as Record<string, unknown>)
      .id as string;
    const bootB1 = await req("GET", "/v1/bootstrap", "token-b");
    const syncedIdB = (
      bootB1.json.contacts as Array<Record<string, unknown>>
    ).find((c) => c.linkedUid === UID_A)!.id as string;

    const sharedLoan = await req("POST", "/v1/loans", "token-a", {
      id: "loan_shared_del_1",
      contactId: syncedIdA,
      counterpartyUid: UID_B,
      isLending: true,
      amountPaisa: 4000,
      note: "Rickshaw",
      walletId: walletIdA,
      occurredAt: "2026-04-02T10:00:00.000Z",
    });
    assert.equal(sharedLoan.status, 201);

    // Unsettled balance blocks delete for A
    const blockedSyncedA = await req(
      "DELETE",
      `/v1/contacts/${encodeURIComponent(syncedIdA)}`,
      "token-a",
    );
    assert.equal(blockedSyncedA.status, 409);

    // Repay so net == 0, but B still has pending resolution on both entries
    const sharedRepay = await req("POST", "/v1/loans/repay", "token-a", {
      id: "repay_shared_del_1",
      contactId: syncedIdA,
      counterpartyUid: UID_B,
      isReceiving: true,
      isFullSettlement: true,
      amountPaisa: 4000,
      walletId: walletIdA,
      note: "Returned",
      occurredAt: "2026-04-02T12:00:00.000Z",
    });
    assert.equal(sharedRepay.status, 201);

    // B still has pending counterparty resolutions -> 409 for B
    const blockedPendingB = await req(
      "DELETE",
      `/v1/contacts/${encodeURIComponent(syncedIdB)}`,
      "token-b",
    );
    assert.equal(blockedPendingB.status, 409);

    // Resolve B's pending entries via dismiss
    await req("POST", "/v1/loans/loan_shared_del_1/resolve", "token-b", {
      resolution: "dismissed",
    });
    await req("POST", "/v1/loans/repay_shared_del_1/resolve", "token-b", {
      resolution: "dismissed",
    });

    // Now B can delete the settled & resolved synced contact
    const delSyncedB = await req(
      "DELETE",
      `/v1/contacts/${encodeURIComponent(syncedIdB)}`,
      "token-b",
    );
    assert.equal(delSyncedB.status, 200);
    assert.deepEqual(delSyncedB.json, { deleted: true, id: syncedIdB });

    // Subsequent bootstrap for BOTH A and B must NOT auto-heal/resurrect the contact or shared loans
    const bootAAfter = await req("GET", "/v1/bootstrap", "token-a");
    const bootBAfter = await req("GET", "/v1/bootstrap", "token-b");
    assert.equal(
      (bootAAfter.json.contacts as Array<Record<string, unknown>>).some(
        (c) => c.linkedUid === UID_B,
      ),
      false,
    );
    assert.equal(
      (bootBAfter.json.contacts as Array<Record<string, unknown>>).some(
        (c) => c.linkedUid === UID_A,
      ),
      false,
    );
    assert.equal(
      (bootAAfter.json.sharedLoans as Array<Record<string, unknown>>).some(
        (l) => l.id === "loan_shared_del_1",
      ),
      false,
    );
  });

  it("DELETE /v1/contacts/:id succeeds for settled offline contact when sibling has unsettled loan and target has soft-deleted loan", async () => {
    const { req } = makeTestHarness();
    const bootA0 = await req("GET", "/v1/bootstrap", "token-a");
    const walletIdA = (
      bootA0.json.wallets as Array<Record<string, unknown>>
    )[0].id as string;

    // Create target offline contact and sibling offline contact
    const targetRes = await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_offline_target",
      displayName: "Photocopy Mama",
    });
    assert.equal(targetRes.status, 201);

    const siblingRes = await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_offline_sibling",
      displayName: "Laundry Bhai",
    });
    assert.equal(siblingRes.status, 201);

    // (a) Sibling offline contact has an active unsettled loan
    const siblingLoan = await req("POST", "/v1/loans", "token-a", {
      id: "loan_sibling_active",
      contactId: "c_offline_sibling",
      isLending: true,
      amountPaisa: 6000,
      note: "Laundry",
      walletId: walletIdA,
      occurredAt: "2026-04-03T10:00:00.000Z",
    });
    assert.equal(siblingLoan.status, 201);

    // (b) Target offline contact has a loan that is then soft-deleted (is_deleted = true)
    const targetLoan = await req("POST", "/v1/loans", "token-a", {
      id: "loan_target_softdel",
      contactId: "c_offline_target",
      isLending: true,
      amountPaisa: 3000,
      note: "Mistaken entry",
      walletId: walletIdA,
      occurredAt: "2026-04-03T11:00:00.000Z",
    });
    assert.equal(targetLoan.status, 201);

    const softDelRes = await req(
      "POST",
      "/v1/loans/loan_target_softdel/delete",
      "token-a",
      { isSharedSynced: false },
    );
    assert.equal(softDelRes.status, 200);

    // Target contact has net == 0 across active loans -> DELETE must succeed (200 OK)
    const delTarget = await req(
      "DELETE",
      "/v1/contacts/c_offline_target",
      "token-a",
    );
    assert.equal(delTarget.status, 200);
    assert.deepEqual(delTarget.json, { deleted: true, id: "c_offline_target" });

    // Sibling contact and its unsettled loan remain intact
    const bootAfter = await req("GET", "/v1/bootstrap", "token-a");
    assert.equal(
      (bootAfter.json.contacts as Array<Record<string, unknown>>).some(
        (c) => c.id === "c_offline_target",
      ),
      false,
    );
    assert.equal(
      (bootAfter.json.contacts as Array<Record<string, unknown>>).some(
        (c) => c.id === "c_offline_sibling",
      ),
      true,
    );
    assert.equal(
      (bootAfter.json.localLoans as Array<Record<string, unknown>>).some(
        (l) => l.id === "loan_sibling_active" && l.isDeleted === false,
      ),
      true,
    );
  });

  it("wallet createdAt baseline refreshes on /wallets/initial, stays intact on expense, and pre-wallet loan omits wallet coupling", async () => {
    const { pool, req } = makeTestHarness();

    const initRes = await req("PUT", "/v1/wallets/initial", "token-a", {
      wallets: [
        {
          id: "wallet_cash",
          name: "Hand Cash",
          type: "handCash",
          balancePaisa: 5000,
          isDefault: true,
        },
      ],
    });
    assert.equal(initRes.status, 200);
    const wallets1 = initRes.json.wallets as Array<Record<string, unknown>>;
    const cash1 = wallets1.find((w) => w.id === "wallet_cash")!;
    assert.equal(typeof cash1.createdAt, "string");
    const baselineCreatedAt = cash1.createdAt;

    // Backdate wallet created_at in DB to simulate elapsed time
    const walletRow = pool.state.wallets.find(
      (w) => w.owner_uid === UID_A && w.id === "wallet_cash",
    )!;
    const oldDate = new Date("2026-12-01T00:00:00.000Z");
    walletRow.created_at = oldDate;
    assert.notEqual(oldDate.toISOString(), baselineCreatedAt);

    // Logging an expense must NOT overwrite created_at
    const expRes = await req("POST", "/v1/transactions/expense", "token-a", {
      id: "tx_exp_baseline_check",
      walletId: "wallet_cash",
      amountPaisa: 1000,
      categoryId: "tong_snacks",
      note: "Tea",
      occurredAt: "2026-12-20T10:00:00.000Z",
    });
    assert.equal(expRes.status, 201);
    const expWallet = expRes.json.wallet as Record<string, unknown>;
    assert.equal(expWallet.createdAt, oldDate.toISOString());
    assert.equal(expWallet.balancePaisa, 4000);

    // PUT /v1/wallets/initial resets opening balance and refreshes created_at
    const resetRes = await req("PUT", "/v1/wallets/initial", "token-a", {
      wallets: [
        {
          id: "wallet_cash",
          name: "Hand Cash",
          type: "handCash",
          balancePaisa: 5000,
          isDefault: true,
        },
      ],
    });
    assert.equal(resetRes.status, 200);
    const cashAfterReset = (
      resetRes.json.wallets as Array<Record<string, unknown>>
    ).find((w) => w.id === "wallet_cash")!;
    assert.notEqual(cashAfterReset.createdAt, oldDate.toISOString());

    // Add offline contact and log a pre-wallet loan (walletId omitted)
    const contactRes = await req("POST", "/v1/contacts/offline", "token-a", {
      id: "c_old_loan",
      displayName: "Rakib",
    });
    assert.equal(contactRes.status, 201);

    const txCountBefore = pool.state.walletTransactions.length;
    const preWalletLoan = await req("POST", "/v1/loans", "token-a", {
      id: "loan_pre_wallet_1",
      contactId: "c_old_loan",
      isLending: true,
      amountPaisa: 10000,
      note: "Lent 4 days ago",
      occurredAt: "2026-12-25T10:00:00.000Z",
    });
    assert.equal(preWalletLoan.status, 201);
    assert.equal(preWalletLoan.json.wallet, undefined);
    assert.equal(preWalletLoan.json.transaction, undefined);
    assert.equal(pool.state.walletTransactions.length, txCountBefore);
    const cashAfterLoan = pool.state.wallets.find(
      (w) => w.owner_uid === UID_A && w.id === "wallet_cash",
    )!;
    assert.equal(Number(cashAfterLoan.balance_paisa), 5000);

    // Deleting pre-wallet loan leaves wallet balance untouched
    const delPreLoan = await req(
      "POST",
      "/v1/loans/loan_pre_wallet_1/delete",
      "token-a",
      { isSharedSynced: false },
    );
    assert.equal(delPreLoan.status, 200);
    const cashAfterDel = pool.state.wallets.find(
      (w) => w.owner_uid === UID_A && w.id === "wallet_cash",
    )!;
    assert.equal(Number(cashAfterDel.balance_paisa), 5000);
  });
});
