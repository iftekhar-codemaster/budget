import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { Hono } from "hono";
import { cors } from "hono/cors";
import {
  createLocalJWKSet,
  exportJWK,
  generateKeyPair,
  SignJWT,
} from "jose";
import {
  createAuthMiddleware,
  createJoseVerifier,
  type AuthEnv,
} from "../src/auth";
import {
  activeCycleWindow,
  canonicalConnectionId,
  generateShortCode,
  normalizeBdPhone,
  sanitizeDisplayName,
  serializeBudgetPlan,
  serializeDirectoryUser,
  serializeLocalLoan,
  serializeSharedLoan,
  serializeWallet,
  toSafeInt,
} from "../src/serializers";

describe("jose EdDSA JWT verifier & auth middleware", () => {
  const ORIGIN = "https://ep-test-auth.neonauth.c-6.ap-southeast-1.aws.neon.tech";
  const VALID_UID = "860DC360-609F-4B7D-9E70-EC93FE6414D3";

  it("verifies real Ed25519 JWT and rejects invalid/tampered/expired/wrong-claim tokens", async () => {
    const { publicKey, privateKey } = await generateKeyPair("EdDSA", {
      crv: "Ed25519",
    });
    const publicJwk = await exportJWK(publicKey);
    publicJwk.kid = "test-ed25519-1";
    publicJwk.alg = "EdDSA";

    const verifier = createJoseVerifier({
      jwks: createLocalJWKSet({ keys: [publicJwk] }),
      issuer: ORIGIN,
      audience: ORIGIN,
    });

    const validJwt = await new SignJWT({
      email: "rafi@hostel.edu",
      name: "Rafi Ahmed",
      role: "authenticated",
    })
      .setProtectedHeader({ alg: "EdDSA", kid: "test-ed25519-1" })
      .setSubject(VALID_UID)
      .setIssuer(ORIGIN)
      .setAudience(ORIGIN)
      .setIssuedAt()
      .setExpirationTime("15m")
      .sign(privateKey);

    const principal = await verifier(validJwt);
    assert.deepEqual(principal, {
      uid: VALID_UID.toLowerCase(),
      email: "rafi@hostel.edu",
      name: "Rafi Ahmed",
    });

    // Expired token -> rejected
    const expiredJwt = await new SignJWT({ email: "rafi@hostel.edu" })
      .setProtectedHeader({ alg: "EdDSA", kid: "test-ed25519-1" })
      .setSubject(VALID_UID)
      .setIssuer(ORIGIN)
      .setAudience(ORIGIN)
      .setIssuedAt(Math.floor(Date.now() / 1000) - 3600)
      .setExpirationTime(Math.floor(Date.now() / 1000) - 60)
      .sign(privateKey);
    assert.equal(await verifier(expiredJwt), null);

    // Wrong issuer (e.g. mistakenly appending /neondb/auth) -> rejected
    const wrongIssJwt = await new SignJWT({})
      .setProtectedHeader({ alg: "EdDSA", kid: "test-ed25519-1" })
      .setSubject(VALID_UID)
      .setIssuer(`${ORIGIN}/neondb/auth`)
      .setAudience(ORIGIN)
      .setExpirationTime("15m")
      .sign(privateKey);
    assert.equal(await verifier(wrongIssJwt), null);

    // Wrong audience -> rejected
    const wrongAudJwt = await new SignJWT({})
      .setProtectedHeader({ alg: "EdDSA", kid: "test-ed25519-1" })
      .setSubject(VALID_UID)
      .setIssuer(ORIGIN)
      .setAudience("https://other.example.com")
      .setExpirationTime("15m")
      .sign(privateKey);
    assert.equal(await verifier(wrongAudJwt), null);

    // Signed with different Ed25519 key -> rejected
    const otherKeys = await generateKeyPair("EdDSA", { crv: "Ed25519" });
    const foreignJwt = await new SignJWT({})
      .setProtectedHeader({ alg: "EdDSA", kid: "test-ed25519-1" })
      .setSubject(VALID_UID)
      .setIssuer(ORIGIN)
      .setAudience(ORIGIN)
      .setExpirationTime("15m")
      .sign(otherKeys.privateKey);
    assert.equal(await verifier(foreignJwt), null);

    // HS256 algorithm confusion -> rejected
    const hs256Jwt = await new SignJWT({})
      .setProtectedHeader({ alg: "HS256" })
      .setSubject(VALID_UID)
      .setIssuer(ORIGIN)
      .setAudience(ORIGIN)
      .setExpirationTime("15m")
      .sign(new TextEncoder().encode("super-secret-hmac-key"));
    assert.equal(await verifier(hs256Jwt), null);

    // Non-UUID subject -> rejected
    const badSubJwt = await new SignJWT({})
      .setProtectedHeader({ alg: "EdDSA", kid: "test-ed25519-1" })
      .setSubject("not-a-uuid")
      .setIssuer(ORIGIN)
      .setAudience(ORIGIN)
      .setExpirationTime("15m")
      .sign(privateKey);
    assert.equal(await verifier(badSubJwt), null);

    // Middleware integration: CORS headers present on 401 & valid token passes through
    const app = new Hono<AuthEnv>();
    app.use("*", cors({ origin: "*" }));
    app.use("/v1/*", createAuthMiddleware(verifier));
    app.get("/v1/whoami", (c) => c.json(c.get("user")));

    const unauthRes = await app.request("/v1/whoami");
    assert.equal(unauthRes.status, 401);
    assert.equal(unauthRes.headers.get("access-control-allow-origin"), "*");

    const okRes = await app.request("/v1/whoami", {
      headers: { Authorization: `Bearer ${validJwt}` },
    });
    assert.equal(okRes.status, 200);
    assert.deepEqual(await okRes.json(), {
      uid: VALID_UID.toLowerCase(),
      email: "rafi@hostel.edu",
      name: "Rafi Ahmed",
    });
  });
});

describe("Serializers & domain utility parity with Dart", () => {
  it("converts Postgres BIGINT strings cleanly to exact JS numbers and rejects floats", () => {
    assert.equal(toSafeInt("5000"), 5000);
    assert.equal(toSafeInt("-1850"), -1850);
    assert.equal(toSafeInt("4284704497"), 4284704497);
    assert.equal(toSafeInt(0n), 0);
    assert.throws(() => toSafeInt("12.5"));
    assert.throws(() => toSafeInt(12.5));
    assert.throws(() => toSafeInt(Number.NaN));
  });

  it("normalizes BD phone numbers identically to Dart IdGenerator.normalizeBdPhone", () => {
    assert.equal(normalizeBdPhone("+880 1711-001122"), "01711001122");
    assert.equal(normalizeBdPhone("8801812345678"), "01812345678");
    assert.equal(normalizeBdPhone("01912 345 678"), "01912345678");
    assert.equal(normalizeBdPhone("   "), null);
    assert.equal(normalizeBdPhone(null), null);
  });

  it("canonicalizes connection IDs and rejects self-links", () => {
    const a = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
    const b = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
    const res = canonicalConnectionId(a.toUpperCase(), b);
    assert.equal(res.userA, b);
    assert.equal(res.userB, a);
    assert.equal(res.connectionId, `${b}_${a}`);
    assert.throws(() => canonicalConnectionId(a, a.toUpperCase()));
  });

  it("computes activeCycleWindow in YYYY-MM-DD format matching Dart LedgerCalculator", () => {
    const c1 = activeCycleWindow(new Date("2026-12-15T10:00:00Z"), 1);
    assert.equal(c1.cycleKey, "2026-12-01");
    assert.equal(c1.startDate.toISOString(), "2026-12-01T00:00:00.000Z");
    assert.equal(c1.endDate.toISOString(), "2026-12-31T23:59:59.000Z");

    const c2 = activeCycleWindow(new Date("2026-01-03T10:00:00Z"), 5);
    assert.equal(c2.cycleKey, "2025-12-05");
    assert.equal(c2.startDate.toISOString(), "2025-12-05T00:00:00.000Z");
    assert.equal(c2.endDate.toISOString(), "2026-01-04T23:59:59.000Z");

    const c3 = activeCycleWindow(new Date("2026-02-28T05:00:00Z"), 28);
    assert.equal(c3.cycleKey, "2026-02-28");
    assert.equal(c3.endDate.toISOString(), "2026-03-27T23:59:59.000Z");
  });

  it("generates 6-char HMxxxx short codes and sanitizes display names", () => {
    for (let i = 0; i < 20; i++) {
      const code = generateShortCode();
      assert.match(code, /^HM[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}$/);
    }
    assert.equal(sanitizeDisplayName("  ", "sakib@buet.ac.bd"), "sakib");
    assert.equal(sanitizeDisplayName("", null), "Hostel Mate");
  });

  it("projects strictly public-safe fields in serializeDirectoryUser and Dart-compatible shapes elsewhere", () => {
    const dir = serializeDirectoryUser({
      uid: "11111111-1111-4111-8111-111111111111",
      display_name: "Nabil",
      short_code: "HM7K4P",
      email: "private@secret.edu",
      phone_normalized: "01711001122",
      bkash_number: "01711001122",
      nagad_number: null,
      photo_url: null,
      budget_cycle_start_day: 5,
      default_wallet_id: "wallet_bkash",
      nightly_reminder_enabled: true,
      nightly_reminder_hour: 22,
      nightly_reminder_minute: 0,
      onboarding_completed: true,
      created_at: new Date(),
      updated_at: new Date(),
    });
    assert.deepEqual(Object.keys(dir).sort(), [
      "bkashNumber",
      "displayName",
      "nagadNumber",
      "phoneNormalized",
      "photoUrl",
      "shortCode",
      "uid",
    ]);
    assert.equal("email" in dir, false);

    const wallet = serializeWallet({
      owner_uid: "11111111-1111-4111-8111-111111111111",
      id: "w_custom",
      name: "Rocket",
      type: "custom",
      balance_paisa: "-4500",
      account_number: "01711001122",
      custom_color_value: "4284704497",
      is_default: false,
      is_archived: false,
      created_at: new Date("2026-12-01T00:00:00Z"),
      updated_at: new Date("2026-12-01T00:00:00Z"),
    });
    assert.equal(typeof wallet.balancePaisa, "number");
    assert.equal(wallet.balancePaisa, -4500);
    assert.equal(wallet.customColorValue, 0xff6366f1);

    const uidA = "11111111-1111-4111-8111-111111111111";
    const uidB = "22222222-2222-4222-8222-222222222222";
    const shared = serializeSharedLoan(
      {
        id: "loan_1",
        connection_id: `${uidA}_${uidB}`,
        participant_a_uid: uidA,
        participant_b_uid: uidB,
        lender_uid: uidA,
        borrower_uid: uidB,
        created_by_uid: uidA,
        counterparty_uid: uidB,
        entry_type: "loan",
        amount_paisa: "5000",
        note: "Tong tea",
        creator_wallet_id: "wallet_cash",
        counterparty_resolution: "pending",
        is_disputed: false,
        dispute_reason: null,
        is_deleted: false,
        occurred_at: new Date("2026-12-01T12:00:00Z"),
        created_at: new Date("2026-12-01T12:00:00Z"),
        updated_at: new Date("2026-12-01T12:00:00Z"),
      },
      uidB,
    );
    assert.equal(shared.contactId, `c_${uidA}`);
    assert.equal(shared.lenderUid, uidA);
    assert.equal(shared.borrowerUid, uidB);
    assert.deepEqual(shared.participantIds, [uidA, uidB]);
    assert.equal(shared.isSharedSynced, true);
    assert.equal(shared.amountPaisa, 5000);
    assert.equal(shared.updatedAt, "2026-12-01T12:00:00.000Z");

    const local = serializeLocalLoan({
      id: "loan_local_1",
      owner_uid: uidA,
      contact_id: "c_tong",
      lender_id: uidA,
      borrower_id: "local:c_tong",
      created_by_uid: uidA,
      entry_type: "loan",
      amount_paisa: "4000",
      note: "Tea",
      creator_wallet_id: null,
      is_disputed: false,
      dispute_reason: null,
      is_deleted: false,
      occurred_at: new Date("2026-12-01T12:00:00Z"),
      created_at: new Date("2026-12-01T12:00:00Z"),
      updated_at: new Date("2026-12-01T12:00:00Z"),
    });
    assert.equal(local.isSharedSynced, false);
    assert.equal(local.counterpartyResolution, "not_applicable");
    assert.deepEqual(local.participantIds, []);
    assert.equal(local.amountPaisa, 4000);
    assert.equal(local.updatedAt, "2026-12-01T12:00:00.000Z");

    const budget = serializeBudgetPlan({
      owner_uid: uidA,
      cycle_key: "2026-12-01",
      total_limit_paisa: "600000",
      start_date: new Date("2026-12-01T00:00:00Z"),
      end_date: new Date("2026-12-31T23:59:59Z"),
      category_limits_paisa: { meal_dining: "300000", tong_snacks: 50000 },
      updated_at: new Date("2026-12-01T00:00:00Z"),
    });
    assert.equal(budget.totalLimitPaisa, 600000);
    assert.deepEqual(budget.categoryLimitsPaisa, {
      meal_dining: 300000,
      tong_snacks: 50000,
    });
  });
});
