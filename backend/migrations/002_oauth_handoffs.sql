-- HisabMate v1.5.0 Migration: Short-lived Google OAuth mobile handoff records.
-- Does NOT modify 001_initial_schema.sql. 100% idempotent.

BEGIN;

CREATE TABLE IF NOT EXISTS public.oauth_handoffs (
  attempt_id text PRIMARY KEY
    CHECK (char_length(btrim(attempt_id)) BETWEEN 16 AND 128),
  poll_token_hash text NOT NULL
    CHECK (char_length(poll_token_hash) = 64),
  verifier text,
  error_message text,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_oauth_handoffs_expires_at
  ON public.oauth_handoffs (expires_at);

COMMIT;
