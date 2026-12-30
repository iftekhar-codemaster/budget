import { randomInt } from "node:crypto";
import { ApiError } from "./errors";

const SHORT_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

export function toSafeInt(value: unknown, field = "integer"): number {
  if (typeof value === "number") {
    if (!Number.isSafeInteger(value)) {
      throw new ApiError(500, `Unsafe integer value for ${field}`);
    }
    return value;
  }
  if (typeof value === "bigint") {
    const num = Number(value);
    if (!Number.isSafeInteger(num)) {
      throw new ApiError(500, `Unsafe bigint value for ${field}`);
    }
    return num;
  }
  if (typeof value === "string" && /^-?\d+$/.test(value.trim())) {
    const num = Number(value.trim());
    if (!Number.isSafeInteger(num)) {
      throw new ApiError(500, `Unsafe integer string for ${field}`);
    }
    return num;
  }
  throw new ApiError(500, `Invalid integer value for ${field}`);
}

export function toIsoUtc(value: Date | string): string {
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) {
    throw new ApiError(500, "Invalid timestamp stored in database");
  }
  return date.toISOString();
}

export function normalizeBdPhone(
  raw: string | null | undefined,
): string | null {
  if (raw === null || raw === undefined) {
    return null;
  }
  const digits = raw.replace(/[^0-9]/g, "");
  if (digits.length === 0) {
    return null;
  }
  if (digits.startsWith("880") && digits.length === 13) {
    return digits.slice(2);
  }
  if (digits.startsWith("01") && digits.length === 11) {
    return digits;
  }
  return digits;
}

export function sanitizeDisplayName(
  raw: string | null | undefined,
  email?: string | null,
): string {
  const cleaned = (raw ?? "").trim();
  if (cleaned.length > 0) {
    return cleaned.slice(0, 60);
  }
  if (email && email.includes("@")) {
    const prefix = email.split("@")[0].trim();
    if (prefix.length > 0) {
      return prefix.slice(0, 60);
    }
  }
  return "Hostel Mate";
}

export function generateShortCode(): string {
  let code = "HM";
  for (let i = 0; i < 4; i++) {
    code += SHORT_CODE_ALPHABET[randomInt(0, SHORT_CODE_ALPHABET.length)];
  }
  return code;
}

export function canonicalConnectionId(
  uidA: string,
  uidB: string,
): { connectionId: string; userA: string; userB: string } {
  const normA = uidA.trim().toLowerCase();
  const normB = uidB.trim().toLowerCase();
  if (normA === normB) {
    throw new ApiError(400, "Cannot create connection with yourself");
  }
  const [userA, userB] = normA < normB ? [normA, normB] : [normB, normA];
  return {
    connectionId: `${userA}_${userB}`,
    userA,
    userB,
  };
}

export function activeCycleWindow(
  now: Date,
  cycleStartDay: number,
): { cycleKey: string; startDate: Date; endDate: Date } {
  const safeStartDay = Math.min(28, Math.max(1, Math.trunc(cycleStartDay)));
  const year = now.getUTCFullYear();
  const month = now.getUTCMonth(); // 0-indexed
  const day = now.getUTCDate();

  let startYear: number;
  let startMonth: number;
  let nextYear: number;
  let nextMonth: number;

  if (day >= safeStartDay) {
    startYear = year;
    startMonth = month;
    const nextStart = new Date(Date.UTC(year, month + 1, safeStartDay));
    nextYear = nextStart.getUTCFullYear();
    nextMonth = nextStart.getUTCMonth();
  } else {
    const prevStart = new Date(Date.UTC(year, month - 1, safeStartDay));
    startYear = prevStart.getUTCFullYear();
    startMonth = prevStart.getUTCMonth();
    nextYear = year;
    nextMonth = month;
  }

  const startDate = new Date(Date.UTC(startYear, startMonth, safeStartDay, 0, 0, 0, 0));
  const nextCycleStart = new Date(Date.UTC(nextYear, nextMonth, safeStartDay, 0, 0, 0, 0));
  const endDate = new Date(nextCycleStart.getTime() - 1000); // previous day 23:59:59Z

  const yyyy = String(startDate.getUTCFullYear()).padStart(4, "0");
  const mm = String(startDate.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(startDate.getUTCDate()).padStart(2, "0");

  return {
    cycleKey: `${yyyy}-${mm}-${dd}`,
    startDate,
    endDate,
  };
}

// --- Database Row Shapes ---

export interface UserProfileRow extends Record<string, unknown> {
  uid: string;
  display_name: string;
  short_code: string;
  email: string | null;
  phone_normalized: string | null;
  bkash_number: string | null;
  nagad_number: string | null;
  photo_url: string | null;
  budget_cycle_start_day: number | string;
  default_wallet_id: string;
  nightly_reminder_enabled: boolean;
  nightly_reminder_hour: number | string;
  nightly_reminder_minute: number | string;
  onboarding_completed: boolean;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface WalletRow extends Record<string, unknown> {
  owner_uid: string;
  id: string;
  name: string;
  type: string;
  balance_paisa: string | number | bigint;
  account_number: string | null;
  custom_color_value: string | number | bigint | null;
  is_default: boolean;
  is_archived: boolean;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface WalletTransactionRow extends Record<string, unknown> {
  id: string;
  owner_uid: string;
  type: string;
  amount_paisa: string | number | bigint;
  wallet_id: string;
  to_wallet_id: string | null;
  category_id: string | null;
  note: string;
  linked_loan_entry_id: string | null;
  contact_name_snapshot: string | null;
  counts_toward_budget: boolean;
  occurred_at: Date | string;
  created_at: Date | string;
}

export interface ContactRow extends Record<string, unknown> {
  owner_uid: string;
  id: string;
  display_name: string;
  phone_normalized: string | null;
  bkash_number: string | null;
  nagad_number: string | null;
  is_pinned: boolean;
  linked_uid: string | null;
  connection_id: string | null;
  short_code: string | null;
  role_tag: string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface SharedLoanRow extends Record<string, unknown> {
  id: string;
  connection_id: string;
  participant_a_uid: string;
  participant_b_uid: string;
  lender_uid: string;
  borrower_uid: string;
  created_by_uid: string;
  counterparty_uid: string;
  entry_type: string;
  amount_paisa: string | number | bigint;
  note: string;
  creator_wallet_id: string | null;
  counterparty_resolution: string;
  is_disputed: boolean;
  dispute_reason: string | null;
  is_deleted: boolean;
  occurred_at: Date | string;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface LocalLoanRow extends Record<string, unknown> {
  id: string;
  owner_uid: string;
  contact_id: string;
  lender_id: string;
  borrower_id: string;
  created_by_uid: string;
  entry_type: string;
  amount_paisa: string | number | bigint;
  note: string;
  creator_wallet_id: string | null;
  is_disputed: boolean;
  dispute_reason: string | null;
  is_deleted: boolean;
  occurred_at: Date | string;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface BudgetPlanRow extends Record<string, unknown> {
  owner_uid: string;
  cycle_key: string;
  total_limit_paisa: string | number | bigint;
  start_date: Date | string;
  end_date: Date | string;
  category_limits_paisa: Record<string, unknown> | string;
  updated_at: Date | string;
}

// --- API JSON Serializers (1-to-1 Dart Model.fromMap compatibility) ---

export function serializeUser(row: UserProfileRow) {
  return {
    uid: row.uid,
    displayName: row.display_name,
    shortCode: row.short_code,
    email: row.email ?? null,
    phoneNormalized: row.phone_normalized ?? null,
    bkashNumber: row.bkash_number ?? null,
    nagadNumber: row.nagad_number ?? null,
    photoUrl: row.photo_url ?? null,
    budgetCycleStartDay: toSafeInt(
      row.budget_cycle_start_day,
      "budgetCycleStartDay",
    ),
    defaultWalletId: row.default_wallet_id,
    nightlyReminderEnabled: Boolean(row.nightly_reminder_enabled),
    nightlyReminderHour: toSafeInt(
      row.nightly_reminder_hour,
      "nightlyReminderHour",
    ),
    nightlyReminderMinute: toSafeInt(
      row.nightly_reminder_minute,
      "nightlyReminderMinute",
    ),
    onboardingCompleted: Boolean(row.onboarding_completed),
  };
}

export function serializeDirectoryUser(row: UserProfileRow) {
  return {
    uid: row.uid,
    displayName: row.display_name,
    shortCode: row.short_code,
    phoneNormalized: row.phone_normalized ?? null,
    bkashNumber: row.bkash_number ?? null,
    nagadNumber: row.nagad_number ?? null,
    photoUrl: row.photo_url ?? null,
  };
}

export function serializeWallet(row: WalletRow) {
  return {
    id: row.id,
    name: row.name,
    type: row.type,
    balancePaisa: toSafeInt(row.balance_paisa, "balancePaisa"),
    accountNumber: row.account_number ?? null,
    customColorValue:
      row.custom_color_value === null || row.custom_color_value === undefined
        ? null
        : toSafeInt(row.custom_color_value, "customColorValue"),
    isDefault: Boolean(row.is_default),
    isArchived: Boolean(row.is_archived),
    createdAt: toIsoUtc(row.created_at),
    updatedAt: toIsoUtc(row.updated_at),
  };
}

export function serializeTransaction(row: WalletTransactionRow) {
  return {
    id: row.id,
    type: row.type,
    amountPaisa: toSafeInt(row.amount_paisa, "amountPaisa"),
    walletId: row.wallet_id,
    toWalletId: row.to_wallet_id ?? null,
    categoryId: row.category_id ?? null,
    note: row.note ?? "",
    linkedLoanEntryId: row.linked_loan_entry_id ?? null,
    contactNameSnapshot: row.contact_name_snapshot ?? null,
    countsTowardBudget: Boolean(row.counts_toward_budget),
    occurredAt: toIsoUtc(row.occurred_at),
    createdAt: toIsoUtc(row.created_at),
  };
}

export function serializeContact(row: ContactRow) {
  return {
    id: row.id,
    displayName: row.display_name,
    phoneNormalized: row.phone_normalized ?? null,
    bkashNumber: row.bkash_number ?? null,
    nagadNumber: row.nagad_number ?? null,
    isPinned: Boolean(row.is_pinned),
    linkedUid: row.linked_uid ?? null,
    connectionId: row.connection_id ?? null,
    shortCode: row.short_code ?? null,
    roleTag: row.role_tag ?? null,
    createdAt: toIsoUtc(row.created_at),
  };
}

export function serializeSharedLoan(
  row: SharedLoanRow,
  viewerUid: string,
  contactIdByConnection?: ReadonlyMap<string, string>,
) {
  const otherUid =
    row.participant_a_uid === viewerUid
      ? row.participant_b_uid
      : row.participant_a_uid;
  const contactId =
    contactIdByConnection?.get(row.connection_id) ?? `c_${otherUid}`;

  return {
    id: row.id,
    contactId,
    connectionId: row.connection_id,
    participantIds: [row.participant_a_uid, row.participant_b_uid],
    lenderUid: row.lender_uid,
    borrowerUid: row.borrower_uid,
    createdByUid: row.created_by_uid,
    entryType: row.entry_type,
    amountPaisa: toSafeInt(row.amount_paisa, "amountPaisa"),
    note: row.note ?? "",
    creatorWalletId: row.creator_wallet_id ?? null,
    counterpartyUid: row.counterparty_uid,
    counterpartyResolution: row.counterparty_resolution,
    isSharedSynced: true,
    isDisputed: Boolean(row.is_disputed),
    disputeReason: row.dispute_reason ?? null,
    isDeleted: Boolean(row.is_deleted),
    occurredAt: toIsoUtc(row.occurred_at),
    createdAt: toIsoUtc(row.created_at),
    updatedAt: toIsoUtc(row.updated_at),
  };
}

export function serializeLocalLoan(row: LocalLoanRow) {
  return {
    id: row.id,
    contactId: row.contact_id,
    connectionId: null,
    participantIds: [] as string[],
    lenderUid: row.lender_id,
    borrowerUid: row.borrower_id,
    createdByUid: row.created_by_uid,
    entryType: row.entry_type,
    amountPaisa: toSafeInt(row.amount_paisa, "amountPaisa"),
    note: row.note ?? "",
    creatorWalletId: row.creator_wallet_id ?? null,
    counterpartyUid: null,
    counterpartyResolution: "not_applicable",
    isSharedSynced: false,
    isDisputed: Boolean(row.is_disputed),
    disputeReason: row.dispute_reason ?? null,
    isDeleted: Boolean(row.is_deleted),
    occurredAt: toIsoUtc(row.occurred_at),
    createdAt: toIsoUtc(row.created_at),
    updatedAt: toIsoUtc(row.updated_at),
  };
}

export function serializeBudgetPlan(row: BudgetPlanRow) {
  const rawLimits =
    typeof row.category_limits_paisa === "string"
      ? (JSON.parse(row.category_limits_paisa) as Record<string, unknown>)
      : row.category_limits_paisa ?? {};

  const categoryLimitsPaisa: Record<string, number> = {};
  for (const [key, val] of Object.entries(rawLimits)) {
    categoryLimitsPaisa[key] = toSafeInt(val, `categoryLimitsPaisa.${key}`);
  }

  return {
    cycleKey: row.cycle_key,
    totalLimitPaisa: toSafeInt(row.total_limit_paisa, "totalLimitPaisa"),
    startDate: toIsoUtc(row.start_date),
    endDate: toIsoUtc(row.end_date),
    categoryLimitsPaisa,
  };
}
