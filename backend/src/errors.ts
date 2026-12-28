import type { ContentfulStatusCode } from "hono/utils/http-status";

export class ApiError extends Error {
  readonly status: ContentfulStatusCode;
  readonly code?: string;

  constructor(status: ContentfulStatusCode, message: string, code?: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
  }
}

export const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export const WALLET_TYPES = new Set([
  "handCash",
  "bkash",
  "nagad",
  "custom",
] as const);

export type WalletTypeWire = "handCash" | "bkash" | "nagad" | "custom";

export const RESOLUTIONS = new Set([
  "wallet_applied",
  "expense_logged",
  "dismissed",
] as const);

export type ActionableResolution =
  | "wallet_applied"
  | "expense_logged"
  | "dismissed";

export function getPgErrorCode(err: unknown): string | undefined {
  if (typeof err === "object" && err !== null && "code" in err) {
    const code = (err as { code?: unknown }).code;
    return typeof code === "string" ? code : undefined;
  }
  return undefined;
}

export function isPlainObject(
  value: unknown,
): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export async function readJsonObject(
  req: { json: () => Promise<unknown> },
): Promise<Record<string, unknown>> {
  let body: unknown;
  try {
    body = await req.json();
  } catch {
    throw new ApiError(400, "Invalid JSON request body");
  }
  if (!isPlainObject(body)) {
    throw new ApiError(400, "Request body must be a JSON object");
  }
  return body;
}

export function assertNonEmptyString(
  value: unknown,
  field: string,
  maxLen?: number,
): string {
  if (typeof value !== "string") {
    throw new ApiError(400, `${field} must be a non-empty string`);
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    throw new ApiError(400, `${field} cannot be empty`);
  }
  if (maxLen !== undefined && trimmed.length > maxLen) {
    throw new ApiError(400, `${field} must be at most ${maxLen} characters`);
  }
  return trimmed;
}

export function assertOptionalString(
  value: unknown,
  field: string,
  maxLen?: number,
): string | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value !== "string") {
    throw new ApiError(400, `${field} must be a string or null`);
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    return null;
  }
  if (maxLen !== undefined && trimmed.length > maxLen) {
    throw new ApiError(400, `${field} must be at most ${maxLen} characters`);
  }
  return trimmed;
}

export function assertUuid(value: unknown, field: string): string {
  if (typeof value !== "string") {
    throw new ApiError(400, `${field} must be a valid UUID`);
  }
  const normalized = value.trim().toLowerCase();
  if (!UUID_REGEX.test(normalized)) {
    throw new ApiError(400, `${field} must be a valid UUID`);
  }
  return normalized;
}

export function assertSafeInt(value: unknown, field: string): number {
  if (typeof value !== "number" || !Number.isSafeInteger(value)) {
    throw new ApiError(400, `${field} must be a safe integer`);
  }
  return value;
}

export function assertPositiveInt(value: unknown, field: string): number {
  const n = assertSafeInt(value, field);
  if (n <= 0) {
    throw new ApiError(400, `${field} must be greater than 0`);
  }
  return n;
}

export function assertNonNegativeInt(value: unknown, field: string): number {
  const n = assertSafeInt(value, field);
  if (n < 0) {
    throw new ApiError(400, `${field} must be >= 0`);
  }
  return n;
}

export function assertIntInRange(
  value: unknown,
  field: string,
  min: number,
  max: number,
): number {
  const n = assertSafeInt(value, field);
  if (n < min || n > max) {
    throw new ApiError(400, `${field} must be between ${min} and ${max}`);
  }
  return n;
}

export function assertBoolean(value: unknown, field: string): boolean {
  if (typeof value !== "boolean") {
    throw new ApiError(400, `${field} must be a boolean`);
  }
  return value;
}

export function assertWalletType(value: unknown, field: string): WalletTypeWire {
  if (typeof value !== "string" || !WALLET_TYPES.has(value as WalletTypeWire)) {
    throw new ApiError(
      400,
      `${field} must be one of handCash, bkash, nagad, custom`,
    );
  }
  return value as WalletTypeWire;
}

export function assertArgbColor(
  value: unknown,
  field: string,
): number | null {
  if (value === undefined || value === null) {
    return null;
  }
  const n = assertSafeInt(value, field);
  if (n < 0 || n > 0xffffffff) {
    throw new ApiError(
      400,
      `${field} must be an unsigned 32-bit integer (0..4294967295)`,
    );
  }
  return n;
}

export function assertIsoTimestamp(
  value: unknown,
  field: string,
  defaultNow = false,
): Date {
  if ((value === undefined || value === null) && defaultNow) {
    return new Date();
  }
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new ApiError(400, `${field} must be a valid ISO-8601 timestamp`);
  }
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) {
    throw new ApiError(400, `${field} must be a valid ISO-8601 timestamp`);
  }
  return parsed;
}
