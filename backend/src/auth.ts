import type { MiddlewareHandler } from "hono";
import {
  createRemoteJWKSet,
  jwtVerify,
  type JWTVerifyGetKey,
} from "jose";
import { UUID_REGEX } from "./errors";

export interface AuthPrincipal {
  uid: string;
  email: string;
  name: string;
}

export type TokenVerifier = (token: string) => Promise<AuthPrincipal | null>;

export interface JoseVerifierOptions {
  jwks: JWTVerifyGetKey;
  issuer: string;
  audience: string;
}

export function createJoseVerifier(
  options: JoseVerifierOptions,
): TokenVerifier {
  return async (token: string): Promise<AuthPrincipal | null> => {
    try {
      const { payload } = await jwtVerify(token, options.jwks, {
        algorithms: ["EdDSA"],
        issuer: options.issuer,
        audience: options.audience,
      });

      if (typeof payload.sub !== "string") {
        return null;
      }
      const normalizedUid = payload.sub.trim().toLowerCase();
      if (!UUID_REGEX.test(normalizedUid)) {
        return null;
      }

      return {
        uid: normalizedUid,
        email: typeof payload.email === "string" ? payload.email : "",
        name: typeof payload.name === "string" ? payload.name : "",
      };
    } catch {
      return null;
    }
  };
}

let cachedDefaultVerifier: TokenVerifier | null = null;

function getDefaultVerifier(): TokenVerifier {
  if (!cachedDefaultVerifier) {
    const jwksUrl = process.env.NEON_AUTH_JWKS_URL;
    const baseUrl = process.env.NEON_AUTH_BASE_URL;
    if (!jwksUrl || !baseUrl) {
      throw new Error(
        "NEON_AUTH_JWKS_URL and NEON_AUTH_BASE_URL environment variables are required",
      );
    }
    const jwks = createRemoteJWKSet(new URL(jwksUrl));
    const authOrigin = new URL(baseUrl).origin;
    cachedDefaultVerifier = createJoseVerifier({
      jwks,
      issuer: authOrigin,
      audience: authOrigin,
    });
  }
  return cachedDefaultVerifier;
}

export const defaultVerifyNeonJwt: TokenVerifier = async (token: string) => {
  return getDefaultVerifier()(token);
};

export interface AuthEnv {
  Variables: {
    user: AuthPrincipal;
  };
}

export function createAuthMiddleware(
  verifyToken: TokenVerifier = defaultVerifyNeonJwt,
): MiddlewareHandler<AuthEnv> {
  return async (c, next) => {
    const header = c.req.header("authorization");
    if (!header || !header.toLowerCase().startsWith("bearer ")) {
      return c.json({ error: "Unauthorized" }, 401);
    }
    const token = header.slice(7).trim();
    if (token.length === 0) {
      return c.json({ error: "Unauthorized" }, 401);
    }
    const principal = await verifyToken(token);
    if (!principal) {
      return c.json({ error: "Unauthorized" }, 401);
    }
    c.set("user", principal);
    await next();
  };
}
