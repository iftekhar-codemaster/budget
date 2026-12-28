-- HisabMate Production Schema (Neon Lakebase Postgres 18)
-- Apply via direct connection (DATABASE_URL_UNPOOLED). 100% idempotent.

BEGIN;

-- 1. user_profiles (extends neon_auth."user" with hostel profile, public directory fields, and private settings)
CREATE TABLE IF NOT EXISTS public.user_profiles (
  uid uuid PRIMARY KEY REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  display_name text NOT NULL
    CHECK (char_length(btrim(display_name)) BETWEEN 1 AND 60),
  short_code text NOT NULL
    CHECK (char_length(short_code) BETWEEN 6 AND 10 AND short_code = upper(short_code)),
  email text,
  phone_normalized text,
  bkash_number text,
  nagad_number text,
  photo_url text,
  budget_cycle_start_day smallint NOT NULL DEFAULT 1
    CHECK (budget_cycle_start_day BETWEEN 1 AND 28),
  default_wallet_id text NOT NULL DEFAULT 'wallet_cash'
    CHECK (char_length(btrim(default_wallet_id)) > 0),
  nightly_reminder_enabled boolean NOT NULL DEFAULT true,
  nightly_reminder_hour smallint NOT NULL DEFAULT 22
    CHECK (nightly_reminder_hour BETWEEN 0 AND 23),
  nightly_reminder_minute smallint NOT NULL DEFAULT 0
    CHECK (nightly_reminder_minute BETWEEN 0 AND 59),
  onboarding_completed boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_user_profiles_short_code_upper
  ON public.user_profiles (upper(short_code));

CREATE INDEX IF NOT EXISTS idx_user_profiles_phone_normalized
  ON public.user_profiles (phone_normalized)
  WHERE phone_normalized IS NOT NULL;

-- 2. wallets (composite PK prevents default wallet_cash/wallet_bkash/wallet_nagad collisions across users)
CREATE TABLE IF NOT EXISTS public.wallets (
  owner_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  id text NOT NULL CHECK (char_length(btrim(id)) > 0),
  name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 60),
  type text NOT NULL CHECK (type IN ('handCash', 'bkash', 'nagad', 'custom')),
  -- Signed BIGINT paisa (negative allowed if student logs expense/loan before recording allowance)
  balance_paisa bigint NOT NULL DEFAULT 0,
  account_number text,
  -- BIGINT (NOT int4) because Flutter ARGB Color values (e.g. 0xFF6366F1 = 4284704497) exceed int4 max
  custom_color_value bigint
    CHECK (custom_color_value IS NULL OR (custom_color_value >= 0 AND custom_color_value <= 4294967295)),
  is_default boolean NOT NULL DEFAULT false,
  is_archived boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_uid, id)
);

CREATE INDEX IF NOT EXISTS idx_wallets_owner_active
  ON public.wallets (owner_uid)
  WHERE is_archived = false;

-- 3. wallet_transactions (personal wallet ledger + Smart Wallet Coupling invariant enforced at DB level)
-- NOTE: wallet_id intentionally has NO FK to public.wallets because counterparty 'expense_logged'
-- resolution writes wallet_id = 'paid_on_credit' (bill paid by friend; personal wallets untouched).
CREATE TABLE IF NOT EXISTS public.wallet_transactions (
  id text PRIMARY KEY CHECK (char_length(btrim(id)) > 0),
  owner_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN (
    'expense',
    'income',
    'transfer',
    'transferFee',
    'loanOut',
    'loanIn',
    'repaymentIn',
    'repaymentOut',
    'badDebtWriteOff'
  )),
  amount_paisa bigint NOT NULL CHECK (amount_paisa > 0),
  wallet_id text NOT NULL CHECK (char_length(btrim(wallet_id)) > 0),
  to_wallet_id text,
  category_id text,
  note text NOT NULL DEFAULT '',
  linked_loan_entry_id text,
  contact_name_snapshot text,
  counts_toward_budget boolean NOT NULL,
  occurred_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  -- Smart Wallet Coupling Law enforced at schema level:
  CONSTRAINT chk_smart_wallet_coupling CHECK (
    (type IN ('expense', 'transferFee', 'badDebtWriteOff') AND counts_toward_budget = true)
    OR
    (type IN ('income', 'transfer', 'loanOut', 'loanIn', 'repaymentIn', 'repaymentOut') AND counts_toward_budget = false)
  ),
  CONSTRAINT chk_transfer_distinct_wallets CHECK (
    type <> 'transfer' OR (to_wallet_id IS NOT NULL AND to_wallet_id <> wallet_id)
  )
);

CREATE INDEX IF NOT EXISTS idx_wallet_transactions_owner_occurred
  ON public.wallet_transactions (owner_uid, occurred_at DESC, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_wallet_transactions_linked_loan
  ON public.wallet_transactions (linked_loan_entry_id)
  WHERE linked_loan_entry_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_wallet_transactions_owner_budget
  ON public.wallet_transactions (owner_uid, occurred_at DESC)
  WHERE counts_toward_budget = true;

-- 4. budget_plans (monthly cycle target + JSONB category sub-limits in integer paisa)
CREATE TABLE IF NOT EXISTS public.budget_plans (
  owner_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  cycle_key text NOT NULL CHECK (char_length(btrim(cycle_key)) BETWEEN 1 AND 32),
  total_limit_paisa bigint NOT NULL DEFAULT 0 CHECK (total_limit_paisa >= 0),
  start_date timestamptz NOT NULL,
  end_date timestamptz NOT NULL,
  category_limits_paisa jsonb NOT NULL DEFAULT '{}'::jsonb
    CHECK (jsonb_typeof(category_limits_paisa) = 'object'),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_uid, cycle_key),
  CONSTRAINT chk_budget_cycle_dates CHECK (end_date >= start_date)
);

CREATE INDEX IF NOT EXISTS idx_budget_plans_owner_start
  ON public.budget_plans (owner_uid, start_date DESC);

-- 5. connections (canonical 1-on-1 friendship pair: id = '<user_a_uid>_<user_b_uid>' with user_a_uid < user_b_uid)
CREATE TABLE IF NOT EXISTS public.connections (
  id text PRIMARY KEY,
  user_a_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  user_b_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT chk_connections_ordered CHECK (user_a_uid < user_b_uid),
  CONSTRAINT chk_connections_canonical_id CHECK (id = user_a_uid::text || '_' || user_b_uid::text)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_connections_pair
  ON public.connections (user_a_uid, user_b_uid);

CREATE INDEX IF NOT EXISTS idx_connections_user_b
  ON public.connections (user_b_uid);

-- 6. contacts (hybrid 1-on-1 contacts: linked app friends + offline local contacts like Tong Mama)
-- All FKs use ON DELETE CASCADE so deleting a disposable test user from neon_auth."user"
-- never fails with FK (23503) or partial-null CHECK (23514) errors.
CREATE TABLE IF NOT EXISTS public.contacts (
  owner_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  id text NOT NULL CHECK (char_length(btrim(id)) > 0),
  display_name text NOT NULL CHECK (char_length(btrim(display_name)) BETWEEN 1 AND 80),
  phone_normalized text,
  bkash_number text,
  nagad_number text,
  is_pinned boolean NOT NULL DEFAULT false,
  linked_uid uuid REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  connection_id text REFERENCES public.connections(id) ON DELETE CASCADE,
  short_code text,
  role_tag text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_uid, id),
  CONSTRAINT chk_contacts_sync_pair CHECK ((linked_uid IS NULL) = (connection_id IS NULL)),
  CONSTRAINT chk_contacts_no_self CHECK (linked_uid IS NULL OR linked_uid <> owner_uid)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_contacts_owner_connection
  ON public.contacts (owner_uid, connection_id)
  WHERE connection_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_contacts_owner_linked_uid
  ON public.contacts (owner_uid, linked_uid)
  WHERE linked_uid IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_contacts_owner_created
  ON public.contacts (owner_uid, created_at DESC);

-- 7. shared_loans (instant 2-way synced 1-on-1 micro-loans & repayments; soft-delete only in API)
CREATE TABLE IF NOT EXISTS public.shared_loans (
  id text PRIMARY KEY CHECK (char_length(btrim(id)) > 0),
  connection_id text NOT NULL REFERENCES public.connections(id) ON DELETE CASCADE,
  participant_a_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  participant_b_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  lender_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  borrower_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  created_by_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  counterparty_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  entry_type text NOT NULL CHECK (entry_type IN ('loan', 'repayment', 'settlement')),
  amount_paisa bigint NOT NULL CHECK (amount_paisa > 0),
  note text NOT NULL DEFAULT '',
  creator_wallet_id text,
  counterparty_resolution text NOT NULL DEFAULT 'pending' CHECK (counterparty_resolution IN (
    'not_applicable',
    'pending',
    'wallet_applied',
    'expense_logged',
    'dismissed'
  )),
  is_disputed boolean NOT NULL DEFAULT false,
  dispute_reason text,
  is_deleted boolean NOT NULL DEFAULT false,
  occurred_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT chk_shared_loans_participants_ordered CHECK (participant_a_uid < participant_b_uid),
  CONSTRAINT chk_shared_loans_connection_id CHECK (connection_id = participant_a_uid::text || '_' || participant_b_uid::text),
  CONSTRAINT chk_shared_loans_lender_borrower_distinct CHECK (lender_uid <> borrower_uid),
  CONSTRAINT chk_shared_loans_lender_borrower_in_pair CHECK (
    lender_uid IN (participant_a_uid, participant_b_uid)
    AND borrower_uid IN (participant_a_uid, participant_b_uid)
  ),
  CONSTRAINT chk_shared_loans_creator_counterparty_distinct CHECK (created_by_uid <> counterparty_uid),
  CONSTRAINT chk_shared_loans_creator_counterparty_in_pair CHECK (
    created_by_uid IN (participant_a_uid, participant_b_uid)
    AND counterparty_uid IN (participant_a_uid, participant_b_uid)
  )
);

CREATE INDEX IF NOT EXISTS idx_shared_loans_participant_a_occurred
  ON public.shared_loans (participant_a_uid, occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_shared_loans_participant_b_occurred
  ON public.shared_loans (participant_b_uid, occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_shared_loans_connection_occurred
  ON public.shared_loans (connection_id, occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_shared_loans_pending_counterparty
  ON public.shared_loans (counterparty_uid, occurred_at DESC)
  WHERE counterparty_resolution = 'pending' AND is_deleted = false;

-- 8. local_loans (private loans with offline local contacts like Tong Mama)
CREATE TABLE IF NOT EXISTS public.local_loans (
  id text PRIMARY KEY CHECK (char_length(btrim(id)) > 0),
  owner_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  contact_id text NOT NULL CHECK (char_length(btrim(contact_id)) > 0),
  lender_id text NOT NULL CHECK (char_length(btrim(lender_id)) > 0),
  borrower_id text NOT NULL CHECK (char_length(btrim(borrower_id)) > 0),
  created_by_uid uuid NOT NULL REFERENCES neon_auth."user"(id) ON DELETE CASCADE,
  entry_type text NOT NULL CHECK (entry_type IN ('loan', 'repayment', 'settlement')),
  amount_paisa bigint NOT NULL CHECK (amount_paisa > 0),
  note text NOT NULL DEFAULT '',
  creator_wallet_id text,
  is_disputed boolean NOT NULL DEFAULT false,
  dispute_reason text,
  is_deleted boolean NOT NULL DEFAULT false,
  occurred_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (owner_uid, contact_id) REFERENCES public.contacts(owner_uid, id) ON DELETE CASCADE,
  CONSTRAINT chk_local_loans_creator_owner CHECK (created_by_uid = owner_uid),
  CONSTRAINT chk_local_loans_lender_borrower_distinct CHECK (lender_id <> borrower_id)
);

CREATE INDEX IF NOT EXISTS idx_local_loans_owner_occurred
  ON public.local_loans (owner_uid, occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_local_loans_owner_contact
  ON public.local_loans (owner_uid, contact_id, occurred_at DESC);

COMMIT;
