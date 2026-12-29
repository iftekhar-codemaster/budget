import { Hono } from "hono";
import { cors } from "hono/cors";
import {
  createAuthMiddleware,
  defaultVerifyNeonJwt,
  type AuthEnv,
  type TokenVerifier,
} from "./auth";
import type { QueryablePool } from "./db";
import { ApiError, getPgErrorCode } from "./errors";
import { createBudgetRoutes } from "./routes/budgets";
import { createContactRoutes } from "./routes/contacts";
import { createGoogleOAuthRoutes } from "./routes/google_oauth";
import { createLoanRoutes } from "./routes/loans";
import { createMeRoutes } from "./routes/me";
import { createWalletRoutes } from "./routes/wallets";

export interface AppDeps {
  pool: QueryablePool;
  verifyToken?: TokenVerifier;
}

export function createApp(deps: AppDeps): Hono {
  const app = new Hono();

  // CORS mounted globally so 401/error responses always include CORS headers.
  app.use(
    "*",
    cors({
      origin: "*",
      allowMethods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
      allowHeaders: ["Authorization", "Content-Type", "X-Poll-Token"],
      maxAge: 86400,
    }),
  );

  app.onError((err, c) => {
    if (err instanceof ApiError) {
      return c.json(
        { error: err.message, ...(err.code ? { code: err.code } : {}) },
        err.status,
      );
    }

    const pgCode = getPgErrorCode(err);
    if (pgCode === "23505") {
      return c.json({ error: "Resource conflict" }, 409);
    }
    if (pgCode === "22P02" || pgCode === "23514" || pgCode === "22003") {
      return c.json({ error: "Invalid request data" }, 400);
    }
    if (pgCode === "23503") {
      return c.json({ error: "Referenced resource not found" }, 404);
    }

    // Never log raw error objects that might carry connection strings or headers.
    const safeMsg = err instanceof Error ? err.message : "Internal server error";
    console.error(`[hisabmate-api] unhandled error${pgCode ? ` (${pgCode})` : ""}: ${safeMsg}`);
    return c.json({ error: "Internal server error" }, 500);
  });

  app.get("/health", (c) => {
    return c.json({ ok: true, service: "hisabmate-api" }, 200);
  });

  // Public Google OAuth mobile handoff routes (no Bearer JWT required).
  app.route("/auth/google", createGoogleOAuthRoutes(deps.pool));

  const v1 = new Hono<AuthEnv>();
  v1.use("*", createAuthMiddleware(deps.verifyToken ?? defaultVerifyNeonJwt));
  v1.route("/", createMeRoutes(deps.pool));
  v1.route("/", createWalletRoutes(deps.pool));
  v1.route("/", createContactRoutes(deps.pool));
  v1.route("/", createLoanRoutes(deps.pool));
  v1.route("/", createBudgetRoutes(deps.pool));

  app.route("/v1", v1);

  return app;
}
