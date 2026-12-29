import { createHash, timingSafeEqual } from "node:crypto";
import { Hono } from "hono";
import type { QueryablePool } from "../db";
import { ApiError, readJsonObject } from "../errors";

const ATTEMPT_ID_REGEX = /^[A-Za-z0-9_-]{16,128}$/;
const SHA256_HEX_REGEX = /^[0-9a-f]{64}$/;

interface OAuthHandoffRow extends Record<string, unknown> {
  attempt_id: string;
  poll_token_hash: string;
  verifier: string | null;
  error_message: string | null;
  expires_at: Date | string;
}

function escapeHtml(raw: string): string {
  return raw
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function renderCallbackHtml(options: {
  ok: boolean;
  title: string;
  message: string;
}): string {
  const safeTitle = escapeHtml(options.title);
  const safeMessage = escapeHtml(options.message);
  const accent = options.ok ? "#7B72F7" : "#EF4444";
  const badge = options.ok ? "✓" : "!";
  const deepLinkScript = options.ok
    ? `<script>setTimeout(function(){window.location.replace("hisabmate://auth/callback?status=ok");},150);</script>`
    : "";
  const deepLinkButton = options.ok
    ? `<a class="btn" href="hisabmate://auth/callback?status=ok">Return to HisabMate App</a>`
    : `<a class="btn" href="hisabmate://auth/callback?status=error">Back to HisabMate App</a>`;

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>${safeTitle} — HisabMate</title>
  <style>
    body {
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      background: #F6F7FA;
      color: #141519;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      padding: 20px;
      box-sizing: border-box;
    }
    .card {
      width: 100%;
      max-width: 400px;
      background: #FFFFFF;
      border: 1px solid #E6E8EF;
      border-radius: 28px;
      padding: 32px 24px;
      text-align: center;
      box-shadow: 0 12px 32px rgba(20, 21, 25, 0.08);
    }
    .badge {
      width: 56px;
      height: 56px;
      border-radius: 18px;
      background: ${accent};
      color: #FFFFFF;
      font-size: 28px;
      font-weight: 800;
      line-height: 56px;
      margin: 0 auto 18px;
    }
    h1 {
      margin: 0 0 8px;
      font-size: 22px;
      font-weight: 800;
      letter-spacing: -0.4px;
    }
    p {
      margin: 0 0 24px;
      font-size: 14px;
      line-height: 1.5;
      color: #5C6170;
    }
    .btn {
      display: inline-block;
      background: #141519;
      color: #FFFFFF;
      text-decoration: none;
      font-weight: 700;
      font-size: 14px;
      padding: 13px 22px;
      border-radius: 999px;
    }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge">${badge}</div>
    <h1>${safeTitle}</h1>
    <p>${safeMessage}</p>
    ${deepLinkButton}
  </div>
  ${deepLinkScript}
</body>
</html>`;
}

export function createGoogleOAuthRoutes(pool: QueryablePool): Hono {
  const routes = new Hono();
  let tableEnsured = false;

  async function ensureHandoffTable(): Promise<void> {
    if (tableEnsured) return;
    await pool.query(
      `CREATE TABLE IF NOT EXISTS public.oauth_handoffs (
         attempt_id text PRIMARY KEY CHECK (char_length(btrim(attempt_id)) BETWEEN 16 AND 128),
         poll_token_hash text NOT NULL CHECK (char_length(poll_token_hash) = 64),
         verifier text,
         error_message text,
         expires_at timestamptz NOT NULL,
         created_at timestamptz NOT NULL DEFAULT now()
       )`,
    );
    tableEnsured = true;
  }

  routes.post("/start", async (c) => {
    await ensureHandoffTable();
    const body = await readJsonObject(c.req);
    const attemptId =
      typeof body.attemptId === "string" ? body.attemptId.trim() : "";
    const pollTokenHash =
      typeof body.pollTokenHash === "string"
        ? body.pollTokenHash.trim().toLowerCase()
        : "";

    if (!ATTEMPT_ID_REGEX.test(attemptId)) {
      throw new ApiError(400, "Invalid attemptId format");
    }
    if (!SHA256_HEX_REGEX.test(pollTokenHash)) {
      throw new ApiError(400, "Invalid pollTokenHash format");
    }

    await pool.query(
      `DELETE FROM public.oauth_handoffs WHERE expires_at < now()`,
    );

    const expiresAt = new Date(Date.now() + 10 * 60 * 1000);
    await pool.query(
      `INSERT INTO public.oauth_handoffs (attempt_id, poll_token_hash, expires_at)
       VALUES ($1, $2, $3)
       ON CONFLICT (attempt_id) DO NOTHING`,
      [attemptId, pollTokenHash, expiresAt],
    );

    return c.json({ ok: true }, 201);
  });

  routes.get("/callback", async (c) => {
    await ensureHandoffTable();
    c.header("Cache-Control", "no-store");

    const attemptId = (c.req.query("attempt") ?? "").trim();
    const verifier = (c.req.query("neon_auth_session_verifier") ?? "").trim();
    const errParam = (
      c.req.query("error_description") ??
      c.req.query("error") ??
      ""
    ).trim();

    if (!ATTEMPT_ID_REGEX.test(attemptId)) {
      return c.html(
        renderCallbackHtml({
          ok: false,
          title: "Invalid Sign-In Link",
          message:
            "This Google Sign-In callback link is missing or invalid. Please return to HisabMate and try again.",
        }),
        200,
      );
    }

    if (errParam.length > 0) {
      const safeMsg = errParam.slice(0, 240);
      await pool.query(
        `UPDATE public.oauth_handoffs
         SET error_message = $2
         WHERE attempt_id = $1 AND expires_at > now()`,
        [attemptId, safeMsg],
      );
      const isAccountNotLinked = errParam === "account_not_linked";
      return c.html(
        renderCallbackHtml({
          ok: false,
          title: isAccountNotLinked
            ? "Account Already Exists"
            : "Sign-In Cancelled",
          message: isAccountNotLinked
            ? "This email already has an Email & Password account in HisabMate. Return to the app and sign in with your password."
            : safeMsg,
        }),
        200,
      );
    }

    if (verifier.length === 0) {
      const missingMsg = "Google Sign-In did not return a session verifier.";
      await pool.query(
        `UPDATE public.oauth_handoffs
         SET error_message = $2
         WHERE attempt_id = $1 AND expires_at > now()`,
        [attemptId, missingMsg],
      );
      return c.html(
        renderCallbackHtml({
          ok: false,
          title: "Sign-In Incomplete",
          message: missingMsg,
        }),
        200,
      );
    }

    const updated = await pool.query<OAuthHandoffRow>(
      `UPDATE public.oauth_handoffs
       SET verifier = $2, error_message = NULL
       WHERE attempt_id = $1 AND expires_at > now()
       RETURNING attempt_id`,
      [attemptId, verifier],
    );

    if (updated.rows.length === 0) {
      return c.html(
        renderCallbackHtml({
          ok: false,
          title: "Sign-In Expired",
          message:
            "This sign-in session has expired. Please return to HisabMate and tap Continue with Google again.",
        }),
        200,
      );
    }

    return c.html(
      renderCallbackHtml({
        ok: true,
        title: "Signed in to HisabMate!",
        message: "Returning to the app now. You can close this tab if it stays open.",
      }),
      200,
    );
  });

  routes.get("/poll", async (c) => {
    await ensureHandoffTable();
    c.header("Cache-Control", "no-store");

    const attemptId = (c.req.query("attempt") ?? "").trim();
    const pollToken = (c.req.header("X-Poll-Token") ?? "").trim();

    if (!ATTEMPT_ID_REGEX.test(attemptId)) {
      throw new ApiError(400, "Invalid attempt parameter");
    }
    if (pollToken.length < 16 || pollToken.length > 256) {
      throw new ApiError(403, "Invalid poll token");
    }

    const res = await pool.query<OAuthHandoffRow>(
      `SELECT attempt_id, poll_token_hash, verifier, error_message, expires_at
       FROM public.oauth_handoffs
       WHERE attempt_id = $1`,
      [attemptId],
    );
    if (res.rows.length === 0) {
      return c.json({ error: "OAuth session expired or not found" }, 404);
    }

    const row = res.rows[0];
    const expiresMs = new Date(row.expires_at).getTime();
    if (Number.isNaN(expiresMs) || expiresMs <= Date.now()) {
      await pool.query(
        `DELETE FROM public.oauth_handoffs WHERE attempt_id = $1`,
        [attemptId],
      );
      return c.json({ error: "OAuth session expired or not found" }, 404);
    }

    const computedHex = createHash("sha256").update(pollToken).digest("hex");
    const expectedBuf = Buffer.from(row.poll_token_hash, "hex");
    const computedBuf = Buffer.from(computedHex, "hex");
    if (
      expectedBuf.length !== computedBuf.length ||
      !timingSafeEqual(expectedBuf, computedBuf)
    ) {
      return c.json({ error: "Invalid poll token" }, 403);
    }

    if (row.error_message) {
      await pool.query(
        `DELETE FROM public.oauth_handoffs WHERE attempt_id = $1`,
        [attemptId],
      );
      return c.json({ status: "error", error: row.error_message }, 200);
    }

    if (row.verifier) {
      await pool.query(
        `DELETE FROM public.oauth_handoffs WHERE attempt_id = $1`,
        [attemptId],
      );
      return c.json({ status: "complete", verifier: row.verifier }, 200);
    }

    return c.json({ status: "pending" }, 200);
  });

  return routes;
}
