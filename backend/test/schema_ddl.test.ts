import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, it } from "node:test";

const ddlPath = resolve(
  process.cwd(),
  "backend/migrations/001_initial_schema.sql",
);
const ddl = readFileSync(ddlPath, "utf8");

describe("001_initial_schema.sql DDL invariants", () => {
  it("declares all 8 tables with CREATE TABLE IF NOT EXISTS", () => {
    const expectedTables = [
      "user_profiles",
      "wallets",
      "wallet_transactions",
      "budget_plans",
      "connections",
      "contacts",
      "shared_loans",
      "local_loans",
    ];
    for (const table of expectedTables) {
      assert.match(
        ddl,
        new RegExp(`CREATE TABLE IF NOT EXISTS public\\.${table}\\b`, "i"),
        `Missing idempotent CREATE TABLE for ${table}`,
      );
    }
  });

  it("uses IF NOT EXISTS on every index declaration", () => {
    const indexLines = ddl
      .split("\n")
      .filter((line) => /^\s*CREATE\s+(UNIQUE\s+)?INDEX\b/i.test(line));
    assert.ok(indexLines.length >= 10, "Expected at least 10 indexes");
    for (const line of indexLines) {
      assert.match(
        line,
        /IF NOT EXISTS/i,
        `Index missing IF NOT EXISTS: ${line}`,
      );
    }
  });

  it("uses ON DELETE CASCADE on every FK to neon_auth.\"user\" and public.connections", () => {
    const authRefs = ddl.match(/REFERENCES\s+neon_auth\."user"\(id\)[^,\n;]*/gi) ?? [];
    assert.ok(authRefs.length >= 14, `Expected >= 14 neon_auth.user FKs, found ${authRefs.length}`);
    for (const ref of authRefs) {
      assert.match(
        ref,
        /ON DELETE CASCADE/i,
        `Expected ON DELETE CASCADE on: ${ref}`,
      );
    }

    const connRefs = ddl.match(/REFERENCES\s+public\.connections\(id\)[^,\n;]*/gi) ?? [];
    assert.equal(connRefs.length, 2, "Expected 2 connections(id) FKs (contacts + shared_loans)");
    for (const ref of connRefs) {
      assert.match(
        ref,
        /ON DELETE CASCADE/i,
        `Expected ON DELETE CASCADE on: ${ref}`,
      );
    }
  });

  it("enforces composite PKs on wallets, contacts, and budget_plans", () => {
    const walletsBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.wallets\s*\([\s\S]*?\);/i)?.[0] ?? "";
    const contactsBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.contacts\s*\([\s\S]*?\);/i)?.[0] ?? "";
    const budgetsBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.budget_plans\s*\([\s\S]*?\);/i)?.[0] ?? "";

    assert.match(walletsBlock, /PRIMARY KEY\s*\(owner_uid,\s*id\)/i);
    assert.match(contactsBlock, /PRIMARY KEY\s*\(owner_uid,\s*id\)/i);
    assert.match(budgetsBlock, /PRIMARY KEY\s*\(owner_uid,\s*cycle_key\)/i);
  });

  it("uses BIGINT for custom_color_value and all paisa columns, and allows negative wallet balances", () => {
    const walletsBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.wallets\s*\([\s\S]*?\);/i)?.[0] ?? "";
    assert.match(walletsBlock, /custom_color_value\s+bigint\b/i);
    assert.match(walletsBlock, /balance_paisa\s+bigint\s+NOT NULL\s+DEFAULT\s+0/i);
    assert.doesNotMatch(walletsBlock, /balance_paisa\s*>=\s*0/i);

    const txBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.wallet_transactions\s*\([\s\S]*?\);/i)?.[0] ?? "";
    assert.match(txBlock, /amount_paisa\s+bigint\s+NOT NULL\s+CHECK\s*\(amount_paisa\s*>\s*0\)/i);
    assert.match(txBlock, /CONSTRAINT\s+chk_smart_wallet_coupling/i);
    // wallet_id must NOT have a hard FK to wallets so 'paid_on_credit' works
    assert.doesNotMatch(txBlock, /REFERENCES\s+public\.wallets/i);

    const sharedLoansBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.shared_loans\s*\([\s\S]*?\);/i)?.[0] ?? "";
    assert.match(sharedLoansBlock, /amount_paisa\s+bigint\s+NOT NULL\s+CHECK\s*\(amount_paisa\s*>\s*0\)/i);

    const localLoansBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.local_loans\s*\([\s\S]*?\);/i)?.[0] ?? "";
    assert.match(localLoansBlock, /amount_paisa\s+bigint\s+NOT NULL\s+CHECK\s*\(amount_paisa\s*>\s*0\)/i);

    const profilesBlock = ddl.match(/CREATE TABLE IF NOT EXISTS public\.user_profiles\s*\([\s\S]*?\);/i)?.[0] ?? "";
    assert.match(profilesBlock, /onboarding_completed\s+boolean\s+NOT NULL\s+DEFAULT\s+false/i);
  });
});
