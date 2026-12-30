import { Hono } from "hono";
import type { AuthEnv } from "../auth";
import { withTransaction, type QueryablePool } from "../db";
import {
  ApiError,
  assertArgbColor,
  assertIsoTimestamp,
  assertNonEmptyString,
  assertNonNegativeInt,
  assertOptionalString,
  assertPositiveInt,
  assertSafeInt,
  readJsonObject,
} from "../errors";
import {
  serializeTransaction,
  serializeWallet,
  type WalletRow,
  type WalletTransactionRow,
} from "../serializers";
import { fetchUserWallets, parseWalletInput } from "./helpers";

export function createWalletRoutes(pool: QueryablePool): Hono<AuthEnv> {
  const routes = new Hono<AuthEnv>();

  routes.put("/wallets/initial", async (c) => {
    const { uid } = c.get("user");
    const body = await readJsonObject(c.req);

    if (!Array.isArray(body.wallets) || body.wallets.length === 0) {
      throw new ApiError(400, "wallets must be a non-empty array");
    }
    const parsedWallets = body.wallets.map((w, idx) =>
      parseWalletInput(w, `wallets[${idx}]`),
    );

    const wallets = await withTransaction(pool, async (client) => {
      const explicitDefault = parsedWallets.find((w) => w.isDefault);
      if (explicitDefault) {
        await client.query(
          `UPDATE public.wallets SET is_default = false, updated_at = now() WHERE owner_uid = $1`,
          [uid],
        );
      }

      for (const w of parsedWallets) {
        await client.query(
          `INSERT INTO public.wallets (
             owner_uid, id, name, type, balance_paisa, account_number,
             custom_color_value, is_default, is_archived, updated_at
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, now())
           ON CONFLICT (owner_uid, id) DO UPDATE SET
             name = EXCLUDED.name,
             type = EXCLUDED.type,
             balance_paisa = EXCLUDED.balance_paisa,
             account_number = EXCLUDED.account_number,
             custom_color_value = EXCLUDED.custom_color_value,
             is_default = EXCLUDED.is_default,
             is_archived = EXCLUDED.is_archived,
             created_at = now(),
             updated_at = now()`,
          [
            uid,
            w.id,
            w.name,
            w.type,
            w.balancePaisa,
            w.accountNumber,
            w.customColorValue,
            w.isDefault,
            w.isArchived,
          ],
        );
      }

      if (explicitDefault) {
        await client.query(
          `UPDATE public.user_profiles SET default_wallet_id = $2, updated_at = now() WHERE uid = $1`,
          [uid, explicitDefault.id],
        );
      }

      return fetchUserWallets(client, uid);
    });

    return c.json({ wallets: wallets.map(serializeWallet) }, 200);
  });

  routes.post("/wallets", async (c) => {
    const { uid } = c.get("user");
    const body = await readJsonObject(c.req);

    const id = assertNonEmptyString(body.id, "id", 100);
    const name = assertNonEmptyString(body.name, "name", 60);
    const accountNumber = assertOptionalString(
      body.accountNumber,
      "accountNumber",
      40,
    );
    const rawBalance =
      body.initialBalancePaisa !== undefined
        ? body.initialBalancePaisa
        : body.balancePaisa !== undefined
          ? body.balancePaisa
          : 0;
    const initialBalancePaisa = assertSafeInt(
      rawBalance,
      "initialBalancePaisa",
    );
    const customColorValue = assertArgbColor(
      body.customColorValue,
      "customColorValue",
    );

    const { wallet, created } = await withTransaction(pool, async (client) => {
      const inserted = await client.query<WalletRow>(
        `INSERT INTO public.wallets (
           owner_uid, id, name, type, balance_paisa, account_number,
           custom_color_value, is_default, is_archived
         ) VALUES ($1, $2, $3, 'custom', $4, $5, $6, false, false)
         ON CONFLICT (owner_uid, id) DO NOTHING
         RETURNING *`,
        [uid, id, name, initialBalancePaisa, accountNumber, customColorValue],
      );
      if (inserted.rows.length > 0) {
        return { wallet: inserted.rows[0], created: true };
      }
      const existing = await client.query<WalletRow>(
        `SELECT * FROM public.wallets WHERE owner_uid = $1 AND id = $2`,
        [uid, id],
      );
      return { wallet: existing.rows[0], created: false };
    });

    return c.json({ wallet: serializeWallet(wallet) }, created ? 201 : 200);
  });

  routes.post("/transactions/expense", async (c) => {
    const { uid } = c.get("user");
    const body = await readJsonObject(c.req);

    const id = assertNonEmptyString(body.id, "id", 120);
    const walletId = assertNonEmptyString(body.walletId, "walletId", 100);
    const amountPaisa = assertPositiveInt(body.amountPaisa, "amountPaisa");
    const categoryId = assertNonEmptyString(body.categoryId, "categoryId", 64);
    const note =
      body.note === undefined || body.note === null
        ? ""
        : typeof body.note === "string"
          ? body.note.trim().slice(0, 500)
          : (() => {
              throw new ApiError(400, "note must be a string");
            })();
    const occurredAt = assertIsoTimestamp(body.occurredAt, "occurredAt", true);

    const result = await withTransaction(pool, async (client) => {
      const inserted = await client.query<WalletTransactionRow>(
        `INSERT INTO public.wallet_transactions (
           id, owner_uid, type, amount_paisa, wallet_id, category_id,
           note, counts_toward_budget, occurred_at
         ) VALUES ($1, $2, 'expense', $3, $4, $5, $6, true, $7)
         ON CONFLICT (id) DO NOTHING
         RETURNING *`,
        [id, uid, amountPaisa, walletId, categoryId, note, occurredAt],
      );

      if (inserted.rows.length === 0) {
        const existingRes = await client.query<WalletTransactionRow>(
          `SELECT * FROM public.wallet_transactions WHERE id = $1`,
          [id],
        );
        const existing = existingRes.rows[0];
        if (!existing || existing.owner_uid !== uid) {
          throw new ApiError(409, "Transaction ID conflict");
        }
        const walletRes = await client.query<WalletRow>(
          `SELECT * FROM public.wallets WHERE owner_uid = $1 AND id = $2`,
          [uid, existing.wallet_id],
        );
        return {
          created: false,
          transaction: existing,
          wallet: walletRes.rows[0] ?? null,
        };
      }

      const walletRes = await client.query<WalletRow>(
        `UPDATE public.wallets
         SET balance_paisa = balance_paisa - $1, updated_at = now()
         WHERE owner_uid = $2 AND id = $3
         RETURNING *`,
        [amountPaisa, uid, walletId],
      );
      if (walletRes.rows.length === 0) {
        throw new ApiError(404, "Wallet not found");
      }

      return {
        created: true,
        transaction: inserted.rows[0],
        wallet: walletRes.rows[0],
      };
    });

    return c.json(
      {
        transaction: serializeTransaction(result.transaction),
        wallet: result.wallet ? serializeWallet(result.wallet) : null,
      },
      result.created ? 201 : 200,
    );
  });

  routes.post("/transactions/income", async (c) => {
    const { uid } = c.get("user");
    const body = await readJsonObject(c.req);

    const id = assertNonEmptyString(body.id, "id", 120);
    const walletId = assertNonEmptyString(body.walletId, "walletId", 100);
    const amountPaisa = assertPositiveInt(body.amountPaisa, "amountPaisa");
    const note =
      body.note === undefined || body.note === null
        ? ""
        : typeof body.note === "string"
          ? body.note.trim().slice(0, 500)
          : (() => {
              throw new ApiError(400, "note must be a string");
            })();
    const occurredAt = assertIsoTimestamp(body.occurredAt, "occurredAt", true);

    const result = await withTransaction(pool, async (client) => {
      const inserted = await client.query<WalletTransactionRow>(
        `INSERT INTO public.wallet_transactions (
           id, owner_uid, type, amount_paisa, wallet_id, category_id,
           note, counts_toward_budget, occurred_at
         ) VALUES ($1, $2, 'income', $3, $4, NULL, $5, false, $6)
         ON CONFLICT (id) DO NOTHING
         RETURNING *`,
        [id, uid, amountPaisa, walletId, note, occurredAt],
      );

      if (inserted.rows.length === 0) {
        const existingRes = await client.query<WalletTransactionRow>(
          `SELECT * FROM public.wallet_transactions WHERE id = $1`,
          [id],
        );
        const existing = existingRes.rows[0];
        if (!existing || existing.owner_uid !== uid) {
          throw new ApiError(409, "Transaction ID conflict");
        }
        const walletRes = await client.query<WalletRow>(
          `SELECT * FROM public.wallets WHERE owner_uid = $1 AND id = $2`,
          [uid, existing.wallet_id],
        );
        return {
          created: false,
          transaction: existing,
          wallet: walletRes.rows[0] ?? null,
        };
      }

      const walletRes = await client.query<WalletRow>(
        `UPDATE public.wallets
         SET balance_paisa = balance_paisa + $1, updated_at = now()
         WHERE owner_uid = $2 AND id = $3
         RETURNING *`,
        [amountPaisa, uid, walletId],
      );
      if (walletRes.rows.length === 0) {
        throw new ApiError(404, "Wallet not found");
      }

      return {
        created: true,
        transaction: inserted.rows[0],
        wallet: walletRes.rows[0],
      };
    });

    return c.json(
      {
        transaction: serializeTransaction(result.transaction),
        wallet: result.wallet ? serializeWallet(result.wallet) : null,
      },
      result.created ? 201 : 200,
    );
  });

  routes.post("/transactions/transfer", async (c) => {
    const { uid } = c.get("user");
    const body = await readJsonObject(c.req);

    const id = assertNonEmptyString(body.id, "id", 120);
    const fromWalletId = assertNonEmptyString(
      body.fromWalletId,
      "fromWalletId",
      100,
    );
    const toWalletId = assertNonEmptyString(
      body.toWalletId,
      "toWalletId",
      100,
    );
    if (fromWalletId === toWalletId) {
      throw new ApiError(400, "fromWalletId and toWalletId must differ");
    }
    const transferAmountPaisa = assertPositiveInt(
      body.transferAmountPaisa,
      "transferAmountPaisa",
    );
    const feePaisa =
      body.feePaisa === undefined
        ? 0
        : assertNonNegativeInt(body.feePaisa, "feePaisa");
    const explicitFeeTxId = assertOptionalString(body.feeTxId, "feeTxId", 120);
    const effectiveFeeTxId = explicitFeeTxId ?? `${id}_fee`;
    if (effectiveFeeTxId === id) {
      throw new ApiError(400, "feeTxId must differ from id");
    }
    const rawNote =
      body.note === undefined || body.note === null
        ? ""
        : typeof body.note === "string"
          ? body.note.trim().slice(0, 480)
          : (() => {
              throw new ApiError(400, "note must be a string");
            })();
    const transferNote = rawNote || "Wallet transfer / Cash-Out";
    const feeNote = rawNote ? `${rawNote} (fee)` : "Cash-Out fee";
    const occurredAt = assertIsoTimestamp(body.occurredAt, "occurredAt", true);

    const result = await withTransaction(pool, async (client) => {
      const insertedTransfer = await client.query<WalletTransactionRow>(
        `INSERT INTO public.wallet_transactions (
           id, owner_uid, type, amount_paisa, wallet_id, to_wallet_id,
           category_id, note, counts_toward_budget, occurred_at
         ) VALUES ($1, $2, 'transfer', $3, $4, $5, NULL, $6, false, $7)
         ON CONFLICT (id) DO NOTHING
         RETURNING *`,
        [
          id,
          uid,
          transferAmountPaisa,
          fromWalletId,
          toWalletId,
          transferNote,
          occurredAt,
        ],
      );

      if (insertedTransfer.rows.length === 0) {
        const existingRes = await client.query<WalletTransactionRow>(
          `SELECT * FROM public.wallet_transactions WHERE id = $1`,
          [id],
        );
        const existing = existingRes.rows[0];
        if (!existing || existing.owner_uid !== uid) {
          throw new ApiError(409, "Transaction ID conflict");
        }
        const txs: WalletTransactionRow[] = [existing];
        const feeRes = await client.query<WalletTransactionRow>(
          `SELECT * FROM public.wallet_transactions WHERE id = $1 AND owner_uid = $2`,
          [effectiveFeeTxId, uid],
        );
        if (feeRes.rows.length > 0) {
          txs.push(feeRes.rows[0]);
        }
        const walletsRes = await client.query<WalletRow>(
          `SELECT * FROM public.wallets WHERE owner_uid = $1 AND id IN ($2, $3)`,
          [uid, existing.wallet_id, existing.to_wallet_id ?? toWalletId],
        );
        const fromWallet = walletsRes.rows.find(
          (w) => w.id === existing.wallet_id,
        );
        const toWallet = walletsRes.rows.find(
          (w) => w.id === (existing.to_wallet_id ?? toWalletId),
        );
        return {
          created: false,
          transactions: txs,
          fromWallet: fromWallet ?? null,
          toWallet: toWallet ?? null,
        };
      }

      // Deadlock-safe sorted FOR UPDATE lock on both wallets
      const [firstId, secondId] =
        fromWalletId < toWalletId
          ? [fromWalletId, toWalletId]
          : [toWalletId, fromWalletId];
      const locked = await client.query<WalletRow>(
        `SELECT * FROM public.wallets
         WHERE owner_uid = $1 AND id IN ($2, $3)
         ORDER BY id ASC
         FOR UPDATE`,
        [uid, firstId, secondId],
      );
      if (locked.rows.length !== 2) {
        throw new ApiError(404, "Source or destination wallet not found");
      }

      const totalDebit = transferAmountPaisa + feePaisa;
      const fromRes = await client.query<WalletRow>(
        `UPDATE public.wallets
         SET balance_paisa = balance_paisa - $1, updated_at = now()
         WHERE owner_uid = $2 AND id = $3
         RETURNING *`,
        [totalDebit, uid, fromWalletId],
      );
      const toRes = await client.query<WalletRow>(
        `UPDATE public.wallets
         SET balance_paisa = balance_paisa + $1, updated_at = now()
         WHERE owner_uid = $2 AND id = $3
         RETURNING *`,
        [transferAmountPaisa, uid, toWalletId],
      );

      const txs: WalletTransactionRow[] = [insertedTransfer.rows[0]];
      if (feePaisa > 0) {
        const insertedFee = await client.query<WalletTransactionRow>(
          `INSERT INTO public.wallet_transactions (
             id, owner_uid, type, amount_paisa, wallet_id, to_wallet_id,
             category_id, note, counts_toward_budget, occurred_at
           ) VALUES ($1, $2, 'transferFee', $3, $4, NULL, 'fees_charges', $5, true, $6)
           ON CONFLICT (id) DO NOTHING
           RETURNING *`,
          [
            effectiveFeeTxId,
            uid,
            feePaisa,
            fromWalletId,
            feeNote,
            occurredAt,
          ],
        );
        if (insertedFee.rows.length === 0) {
          throw new ApiError(409, "Fee transaction ID conflict");
        }
        txs.push(insertedFee.rows[0]);
      }

      return {
        created: true,
        transactions: txs,
        fromWallet: fromRes.rows[0],
        toWallet: toRes.rows[0],
      };
    });

    return c.json(
      {
        transactions: result.transactions.map(serializeTransaction),
        fromWallet: result.fromWallet
          ? serializeWallet(result.fromWallet)
          : null,
        toWallet: result.toWallet ? serializeWallet(result.toWallet) : null,
      },
      result.created ? 201 : 200,
    );
  });

  return routes;
}
