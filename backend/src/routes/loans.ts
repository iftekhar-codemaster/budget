import { Hono } from "hono";
import type { AuthEnv } from "../auth";
import { withTransaction, type QueryableClient, type QueryablePool } from "../db";
import {
  ApiError,
  RESOLUTIONS,
  UUID_REGEX,
  assertBoolean,
  assertIsoTimestamp,
  assertNonEmptyString,
  assertOptionalString,
  assertPositiveInt,
  assertUuid,
  readJsonObject,
  type ActionableResolution,
} from "../errors";
import {
  canonicalConnectionId,
  serializeLocalLoan,
  serializeSharedLoan,
  serializeTransaction,
  serializeWallet,
  toSafeInt,
  type ContactRow,
  type LocalLoanRow,
  type SharedLoanRow,
  type WalletRow,
  type WalletTransactionRow,
} from "../serializers";
import {
  ensureSyncedConnectionAndContacts,
  ensureUserProfile,
  fetchContactIdByConnectionMap,
} from "./helpers";

function resolveSyncedTarget(
  callerUid: string,
  rawCounterpartyUid: unknown,
  rawConnectionId: unknown,
): { counterpartyUid: string; connectionId: string } | null {
  const hasCounterparty =
    rawCounterpartyUid !== undefined &&
    rawCounterpartyUid !== null &&
    rawCounterpartyUid !== "";
  const hasConnection =
    rawConnectionId !== undefined &&
    rawConnectionId !== null &&
    rawConnectionId !== "";

  if (!hasCounterparty && !hasConnection) {
    return null;
  }

  let counterpartyUid: string;
  if (hasCounterparty) {
    counterpartyUid = assertUuid(rawCounterpartyUid, "counterpartyUid");
  } else {
    const connStr = assertNonEmptyString(rawConnectionId, "connectionId", 100);
    const parts = connStr.split("_");
    if (
      parts.length !== 2 ||
      !UUID_REGEX.test(parts[0]) ||
      !UUID_REGEX.test(parts[1])
    ) {
      throw new ApiError(400, "Invalid connectionId format");
    }
    const [a, b] = [parts[0].toLowerCase(), parts[1].toLowerCase()];
    if (a === callerUid) {
      counterpartyUid = b;
    } else if (b === callerUid) {
      counterpartyUid = a;
    } else {
      throw new ApiError(403, "Caller is not a participant in connectionId");
    }
  }

  if (counterpartyUid === callerUid) {
    throw new ApiError(400, "counterpartyUid cannot be the current user");
  }

  const canonical = canonicalConnectionId(callerUid, counterpartyUid);
  if (hasConnection) {
    const provided = assertNonEmptyString(rawConnectionId, "connectionId", 100);
    if (provided !== canonical.connectionId) {
      throw new ApiError(400, "connectionId does not match participants");
    }
  }

  return {
    counterpartyUid,
    connectionId: canonical.connectionId,
  };
}

async function applyOptionalLoanWalletCoupling(
  client: QueryableClient,
  args: {
    ownerUid: string;
    walletId: string | null;
    txId: string;
    txType: "loanOut" | "loanIn" | "repaymentIn" | "repaymentOut";
    amountPaisa: number;
    walletDelta: number;
    note: string;
    linkedLoanEntryId: string;
    contactNameSnapshot: string | null;
    occurredAt: Date;
  },
): Promise<{
  wallet: WalletRow | null;
  transaction: WalletTransactionRow | null;
}> {
  if (!args.walletId) {
    return { wallet: null, transaction: null };
  }

  const insertedTx = await client.query<WalletTransactionRow>(
    `INSERT INTO public.wallet_transactions (
       id, owner_uid, type, amount_paisa, wallet_id, category_id,
       note, linked_loan_entry_id, contact_name_snapshot,
       counts_toward_budget, occurred_at
     ) VALUES ($1, $2, $3, $4, $5, NULL, $6, $7, $8, false, $9)
     ON CONFLICT (id) DO NOTHING
     RETURNING *`,
    [
      args.txId,
      args.ownerUid,
      args.txType,
      args.amountPaisa,
      args.walletId,
      args.note,
      args.linkedLoanEntryId,
      args.contactNameSnapshot,
      args.occurredAt,
    ],
  );

  if (insertedTx.rows.length === 0) {
    throw new ApiError(409, "Transaction ID conflict");
  }

  const walletRes = await client.query<WalletRow>(
    `UPDATE public.wallets
     SET balance_paisa = balance_paisa + $1, updated_at = now()
     WHERE owner_uid = $2 AND id = $3
     RETURNING *`,
    [args.walletDelta, args.ownerUid, args.walletId],
  );
  if (walletRes.rows.length === 0) {
    throw new ApiError(404, "Wallet not found");
  }

  return {
    wallet: walletRes.rows[0],
    transaction: insertedTx.rows[0],
  };
}

async function fetchExistingLinkedTxAndWallet(
  client: QueryableClient,
  ownerUid: string,
  loanId: string,
): Promise<{
  wallet: WalletRow | null;
  transaction: WalletTransactionRow | null;
}> {
  const txRes = await client.query<WalletTransactionRow>(
    `SELECT * FROM public.wallet_transactions
     WHERE owner_uid = $1 AND linked_loan_entry_id = $2
     ORDER BY created_at DESC
     LIMIT 1`,
    [ownerUid, loanId],
  );
  if (txRes.rows.length === 0) {
    return { wallet: null, transaction: null };
  }
  const tx = txRes.rows[0];
  const walletRes = await client.query<WalletRow>(
    `SELECT * FROM public.wallets WHERE owner_uid = $1 AND id = $2`,
    [ownerUid, tx.wallet_id],
  );
  return {
    wallet: walletRes.rows[0] ?? null,
    transaction: tx,
  };
}

export function createLoanRoutes(pool: QueryablePool): Hono<AuthEnv> {
  const routes = new Hono<AuthEnv>();

  routes.post("/loans", async (c) => {
    const principal = c.get("user");
    const uid = principal.uid;
    const body = await readJsonObject(c.req);

    const id = assertNonEmptyString(body.id, "id", 120);
    const txId = assertOptionalString(body.txId, "txId", 120);
    const contactId = assertNonEmptyString(body.contactId, "contactId", 100);
    const isLending = assertBoolean(body.isLending, "isLending");
    const amountPaisa = assertPositiveInt(body.amountPaisa, "amountPaisa");
    const walletId = assertOptionalString(body.walletId, "walletId", 100);
    const rawNote =
      body.note === undefined || body.note === null
        ? ""
        : typeof body.note === "string"
          ? body.note.trim().slice(0, 500)
          : (() => {
              throw new ApiError(400, "note must be a string");
            })();
    const occurredAt = assertIsoTimestamp(body.occurredAt, "occurredAt", true);
    const synced = resolveSyncedTarget(
      uid,
      body.counterpartyUid,
      body.connectionId,
    );

    const result = await withTransaction(pool, async (client) => {
      if (synced) {
        await ensureUserProfile(client, principal);
        const { connectionId, userA, userB, callerContact, targetProfile } =
          await ensureSyncedConnectionAndContacts(
            client,
            uid,
            synced.counterpartyUid,
          );
        const contactName =
          callerContact.display_name || targetProfile.display_name;
        const lenderUid = isLending ? uid : synced.counterpartyUid;
        const borrowerUid = isLending ? synced.counterpartyUid : uid;

        const inserted = await client.query<SharedLoanRow>(
          `INSERT INTO public.shared_loans (
             id, connection_id, participant_a_uid, participant_b_uid,
             lender_uid, borrower_uid, created_by_uid, counterparty_uid,
             entry_type, amount_paisa, note, creator_wallet_id,
             counterparty_resolution, occurred_at
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'loan', $9, $10, $11, 'pending', $12)
           ON CONFLICT (id) DO NOTHING
           RETURNING *`,
          [
            id,
            connectionId,
            userA,
            userB,
            lenderUid,
            borrowerUid,
            uid,
            synced.counterpartyUid,
            amountPaisa,
            rawNote,
            walletId,
            occurredAt,
          ],
        );

        const contactMap = new Map<string, string>([
          [connectionId, callerContact.id],
        ]);

        if (inserted.rows.length === 0) {
          const existingRes = await client.query<SharedLoanRow>(
            `SELECT * FROM public.shared_loans WHERE id = $1`,
            [id],
          );
          const existing = existingRes.rows[0];
          if (!existing || existing.created_by_uid !== uid) {
            throw new ApiError(409, "Loan ID conflict");
          }
          const linked = await fetchExistingLinkedTxAndWallet(client, uid, id);
          return {
            created: false,
            loan: serializeSharedLoan(existing, uid, contactMap),
            wallet: linked.wallet ? serializeWallet(linked.wallet) : undefined,
            transaction: linked.transaction
              ? serializeTransaction(linked.transaction)
              : undefined,
          };
        }

        const txNote =
          rawNote ||
          (isLending ? `Lent to ${contactName}` : `Borrowed from ${contactName}`);
        const coupled = await applyOptionalLoanWalletCoupling(client, {
          ownerUid: uid,
          walletId,
          txId: txId ?? `tx_loan_${id}`,
          txType: isLending ? "loanOut" : "loanIn",
          amountPaisa,
          walletDelta: isLending ? -amountPaisa : amountPaisa,
          note: txNote,
          linkedLoanEntryId: id,
          contactNameSnapshot: contactName,
          occurredAt,
        });

        return {
          created: true,
          loan: serializeSharedLoan(inserted.rows[0], uid, contactMap),
          wallet: coupled.wallet ? serializeWallet(coupled.wallet) : undefined,
          transaction: coupled.transaction
            ? serializeTransaction(coupled.transaction)
            : undefined,
        };
      }

      // Local offline contact loan
      const contactRes = await client.query<ContactRow>(
        `SELECT * FROM public.contacts WHERE owner_uid = $1 AND id = $2`,
        [uid, contactId],
      );
      if (contactRes.rows.length === 0) {
        throw new ApiError(404, "Contact not found");
      }
      const contact = contactRes.rows[0];
      if (contact.linked_uid !== null) {
        throw new ApiError(
          400,
          "Synced contacts require counterpartyUid/connectionId",
        );
      }

      const localParty = `local:${contactId}`;
      const lenderId = isLending ? uid : localParty;
      const borrowerId = isLending ? localParty : uid;

      const inserted = await client.query<LocalLoanRow>(
        `INSERT INTO public.local_loans (
           id, owner_uid, contact_id, lender_id, borrower_id, created_by_uid,
           entry_type, amount_paisa, note, creator_wallet_id, occurred_at
         ) VALUES ($1, $2, $3, $4, $5, $6, 'loan', $7, $8, $9, $10)
         ON CONFLICT (id) DO NOTHING
         RETURNING *`,
        [
          id,
          uid,
          contactId,
          lenderId,
          borrowerId,
          uid,
          amountPaisa,
          rawNote,
          walletId,
          occurredAt,
        ],
      );

      if (inserted.rows.length === 0) {
        const existingRes = await client.query<LocalLoanRow>(
          `SELECT * FROM public.local_loans WHERE id = $1`,
          [id],
        );
        const existing = existingRes.rows[0];
        if (!existing || existing.owner_uid !== uid) {
          throw new ApiError(409, "Loan ID conflict");
        }
        const linked = await fetchExistingLinkedTxAndWallet(client, uid, id);
        return {
          created: false,
          loan: serializeLocalLoan(existing),
          wallet: linked.wallet ? serializeWallet(linked.wallet) : undefined,
          transaction: linked.transaction
            ? serializeTransaction(linked.transaction)
            : undefined,
        };
      }

      const txNote =
        rawNote ||
        (isLending
          ? `Lent to ${contact.display_name}`
          : `Borrowed from ${contact.display_name}`);
      const coupled = await applyOptionalLoanWalletCoupling(client, {
        ownerUid: uid,
        walletId,
        txId: txId ?? `tx_loan_${id}`,
        txType: isLending ? "loanOut" : "loanIn",
        amountPaisa,
        walletDelta: isLending ? -amountPaisa : amountPaisa,
        note: txNote,
        linkedLoanEntryId: id,
        contactNameSnapshot: contact.display_name,
        occurredAt,
      });

      return {
        created: true,
        loan: serializeLocalLoan(inserted.rows[0]),
        wallet: coupled.wallet ? serializeWallet(coupled.wallet) : undefined,
        transaction: coupled.transaction
          ? serializeTransaction(coupled.transaction)
          : undefined,
      };
    });

    const payload: Record<string, unknown> = { loan: result.loan };
    if (result.wallet !== undefined) payload.wallet = result.wallet;
    if (result.transaction !== undefined) payload.transaction = result.transaction;
    return c.json(payload, result.created ? 201 : 200);
  });

  routes.post("/loans/repay", async (c) => {
    const principal = c.get("user");
    const uid = principal.uid;
    const body = await readJsonObject(c.req);

    const id = assertNonEmptyString(body.id, "id", 120);
    const txId = assertOptionalString(body.txId, "txId", 120);
    const contactId = assertNonEmptyString(body.contactId, "contactId", 100);

    let isReceiving: boolean;
    if (body.isReceiving !== undefined) {
      isReceiving = assertBoolean(body.isReceiving, "isReceiving");
    } else if (body.currentUserPaidBack !== undefined) {
      isReceiving = !assertBoolean(
        body.currentUserPaidBack,
        "currentUserPaidBack",
      );
    } else {
      throw new ApiError(400, "isReceiving must be a boolean");
    }

    const isFullSettlement =
      body.isFullSettlement === undefined
        ? false
        : assertBoolean(body.isFullSettlement, "isFullSettlement");
    const entryType = isFullSettlement ? "settlement" : "repayment";
    const amountPaisa = assertPositiveInt(body.amountPaisa, "amountPaisa");
    const walletId = assertOptionalString(body.walletId, "walletId", 100);
    const rawNote =
      body.note === undefined || body.note === null
        ? ""
        : typeof body.note === "string"
          ? body.note.trim().slice(0, 500)
          : (() => {
              throw new ApiError(400, "note must be a string");
            })();
    const loanNote = rawNote || (isFullSettlement ? "Settled up" : "Repayment");
    const occurredAt = assertIsoTimestamp(body.occurredAt, "occurredAt", true);
    const synced = resolveSyncedTarget(
      uid,
      body.counterpartyUid,
      body.connectionId,
    );

    const result = await withTransaction(pool, async (client) => {
      if (synced) {
        await ensureUserProfile(client, principal);
        const { connectionId, userA, userB, callerContact, targetProfile } =
          await ensureSyncedConnectionAndContacts(
            client,
            uid,
            synced.counterpartyUid,
          );
        const contactName =
          callerContact.display_name || targetProfile.display_name;
        const lenderUid = isReceiving ? uid : synced.counterpartyUid;
        const borrowerUid = isReceiving ? synced.counterpartyUid : uid;

        const inserted = await client.query<SharedLoanRow>(
          `INSERT INTO public.shared_loans (
             id, connection_id, participant_a_uid, participant_b_uid,
             lender_uid, borrower_uid, created_by_uid, counterparty_uid,
             entry_type, amount_paisa, note, creator_wallet_id,
             counterparty_resolution, occurred_at
           ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, 'pending', $13)
           ON CONFLICT (id) DO NOTHING
           RETURNING *`,
          [
            id,
            connectionId,
            userA,
            userB,
            lenderUid,
            borrowerUid,
            uid,
            synced.counterpartyUid,
            entryType,
            amountPaisa,
            loanNote,
            walletId,
            occurredAt,
          ],
        );

        const contactMap = new Map<string, string>([
          [connectionId, callerContact.id],
        ]);

        if (inserted.rows.length === 0) {
          const existingRes = await client.query<SharedLoanRow>(
            `SELECT * FROM public.shared_loans WHERE id = $1`,
            [id],
          );
          const existing = existingRes.rows[0];
          if (!existing || existing.created_by_uid !== uid) {
            throw new ApiError(409, "Loan ID conflict");
          }
          const linked = await fetchExistingLinkedTxAndWallet(client, uid, id);
          return {
            created: false,
            loan: serializeSharedLoan(existing, uid, contactMap),
            wallet: linked.wallet ? serializeWallet(linked.wallet) : undefined,
            transaction: linked.transaction
              ? serializeTransaction(linked.transaction)
              : undefined,
          };
        }

        const coupled = await applyOptionalLoanWalletCoupling(client, {
          ownerUid: uid,
          walletId,
          txId: txId ?? `tx_repay_${id}`,
          txType: isReceiving ? "repaymentIn" : "repaymentOut",
          amountPaisa,
          walletDelta: isReceiving ? amountPaisa : -amountPaisa,
          note: loanNote,
          linkedLoanEntryId: id,
          contactNameSnapshot: contactName,
          occurredAt,
        });

        return {
          created: true,
          loan: serializeSharedLoan(inserted.rows[0], uid, contactMap),
          wallet: coupled.wallet ? serializeWallet(coupled.wallet) : undefined,
          transaction: coupled.transaction
            ? serializeTransaction(coupled.transaction)
            : undefined,
        };
      }

      // Local offline contact repayment
      const contactRes = await client.query<ContactRow>(
        `SELECT * FROM public.contacts WHERE owner_uid = $1 AND id = $2`,
        [uid, contactId],
      );
      if (contactRes.rows.length === 0) {
        throw new ApiError(404, "Contact not found");
      }
      const contact = contactRes.rows[0];
      if (contact.linked_uid !== null) {
        throw new ApiError(
          400,
          "Synced contacts require counterpartyUid/connectionId",
        );
      }

      const localParty = `local:${contactId}`;
      const lenderId = isReceiving ? uid : localParty;
      const borrowerId = isReceiving ? localParty : uid;

      const inserted = await client.query<LocalLoanRow>(
        `INSERT INTO public.local_loans (
           id, owner_uid, contact_id, lender_id, borrower_id, created_by_uid,
           entry_type, amount_paisa, note, creator_wallet_id, occurred_at
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
         ON CONFLICT (id) DO NOTHING
         RETURNING *`,
        [
          id,
          uid,
          contactId,
          lenderId,
          borrowerId,
          uid,
          entryType,
          amountPaisa,
          loanNote,
          walletId,
          occurredAt,
        ],
      );

      if (inserted.rows.length === 0) {
        const existingRes = await client.query<LocalLoanRow>(
          `SELECT * FROM public.local_loans WHERE id = $1`,
          [id],
        );
        const existing = existingRes.rows[0];
        if (!existing || existing.owner_uid !== uid) {
          throw new ApiError(409, "Loan ID conflict");
        }
        const linked = await fetchExistingLinkedTxAndWallet(client, uid, id);
        return {
          created: false,
          loan: serializeLocalLoan(existing),
          wallet: linked.wallet ? serializeWallet(linked.wallet) : undefined,
          transaction: linked.transaction
            ? serializeTransaction(linked.transaction)
            : undefined,
        };
      }

      const coupled = await applyOptionalLoanWalletCoupling(client, {
        ownerUid: uid,
        walletId,
        txId: txId ?? `tx_repay_${id}`,
        txType: isReceiving ? "repaymentIn" : "repaymentOut",
        amountPaisa,
        walletDelta: isReceiving ? amountPaisa : -amountPaisa,
        note: loanNote,
        linkedLoanEntryId: id,
        contactNameSnapshot: contact.display_name,
        occurredAt,
      });

      return {
        created: true,
        loan: serializeLocalLoan(inserted.rows[0]),
        wallet: coupled.wallet ? serializeWallet(coupled.wallet) : undefined,
        transaction: coupled.transaction
          ? serializeTransaction(coupled.transaction)
          : undefined,
      };
    });

    const payload: Record<string, unknown> = { loan: result.loan };
    if (result.wallet !== undefined) payload.wallet = result.wallet;
    if (result.transaction !== undefined) payload.transaction = result.transaction;
    return c.json(payload, result.created ? 201 : 200);
  });

  routes.post("/loans/:id/resolve", async (c) => {
    const { uid } = c.get("user");
    const loanId = assertNonEmptyString(c.req.param("id"), "id", 120);
    const body = await readJsonObject(c.req);

    const rawResolution = assertNonEmptyString(body.resolution, "resolution", 32);
    if (!RESOLUTIONS.has(rawResolution as ActionableResolution)) {
      throw new ApiError(
        400,
        "resolution must be wallet_applied, expense_logged, or dismissed",
      );
    }
    const resolution = rawResolution as ActionableResolution;
    const targetWalletId = assertOptionalString(
      body.targetWalletId,
      "targetWalletId",
      100,
    );
    if (resolution === "wallet_applied" && !targetWalletId) {
      throw new ApiError(
        400,
        "targetWalletId is required when resolution is wallet_applied",
      );
    }
    const categoryId =
      assertOptionalString(body.categoryId, "categoryId", 64) ??
      assertOptionalString(body.expenseCategoryId, "expenseCategoryId", 64) ??
      "tong_snacks";
    const txId = assertOptionalString(body.txId, "txId", 120);

    const result = await withTransaction(pool, async (client) => {
      const claimed = await client.query<SharedLoanRow>(
        `UPDATE public.shared_loans
         SET counterparty_resolution = $1, updated_at = now()
         WHERE id = $2
           AND counterparty_uid = $3
           AND counterparty_resolution = 'pending'
           AND is_deleted = false
         RETURNING *`,
        [resolution, loanId, uid],
      );

      const contactMap = await fetchContactIdByConnectionMap(client, uid);

      if (claimed.rows.length === 0) {
        const existingRes = await client.query<SharedLoanRow>(
          `SELECT * FROM public.shared_loans WHERE id = $1`,
          [loanId],
        );
        if (existingRes.rows.length === 0) {
          throw new ApiError(404, "Shared loan not found");
        }
        const existing = existingRes.rows[0];
        if (existing.counterparty_uid !== uid) {
          throw new ApiError(
            403,
            "Only the counterparty can resolve this shared loan",
          );
        }
        if (existing.is_deleted) {
          throw new ApiError(409, "Cannot resolve a deleted loan");
        }
        if (existing.counterparty_resolution === resolution && txId) {
          const txRes = await client.query<WalletTransactionRow>(
            `SELECT * FROM public.wallet_transactions
             WHERE id = $1 AND owner_uid = $2 AND linked_loan_entry_id = $3`,
            [txId, uid, loanId],
          );
          if (txRes.rows.length > 0) {
            const tx = txRes.rows[0];
            const walletRes =
              resolution === "wallet_applied"
                ? await client.query<WalletRow>(
                    `SELECT * FROM public.wallets WHERE owner_uid = $1 AND id = $2`,
                    [uid, tx.wallet_id],
                  )
                : { rows: [] as WalletRow[] };
            return {
              loan: serializeSharedLoan(existing, uid, contactMap),
              wallet: walletRes.rows[0]
                ? serializeWallet(walletRes.rows[0])
                : undefined,
              transaction: serializeTransaction(tx),
            };
          }
        }
        throw new ApiError(409, "Shared loan has already been resolved");
      }

      const loan = claimed.rows[0];
      const amountPaisa = toSafeInt(loan.amount_paisa, "amountPaisa");
      const occurredAt = new Date(loan.occurred_at);
      const effectiveTxId = txId ?? `tx_res_${loanId}`;

      if (resolution === "wallet_applied" && targetWalletId) {
        // Exact 4-case counterparty cash-movement truth table:
        // loan: borrower receives (+loanIn), lender hands out (-loanOut)
        // repayment/settlement: lender receives (+repaymentIn), borrower pays (-repaymentOut)
        const receivedMoney =
          loan.entry_type === "loan"
            ? loan.borrower_uid === uid
            : loan.lender_uid === uid;
        const delta = receivedMoney ? amountPaisa : -amountPaisa;
        const txType: "loanIn" | "loanOut" | "repaymentIn" | "repaymentOut" =
          loan.entry_type === "loan"
            ? receivedMoney
              ? "loanIn"
              : "loanOut"
            : receivedMoney
              ? "repaymentIn"
              : "repaymentOut";

        const walletRes = await client.query<WalletRow>(
          `UPDATE public.wallets
           SET balance_paisa = balance_paisa + $1, updated_at = now()
           WHERE owner_uid = $2 AND id = $3
           RETURNING *`,
          [delta, uid, targetWalletId],
        );
        if (walletRes.rows.length === 0) {
          throw new ApiError(404, "Target wallet not found");
        }

        const insertedTx = await client.query<WalletTransactionRow>(
          `INSERT INTO public.wallet_transactions (
             id, owner_uid, type, amount_paisa, wallet_id, category_id,
             note, linked_loan_entry_id, counts_toward_budget, occurred_at
           ) VALUES ($1, $2, $3, $4, $5, NULL, $6, $7, false, $8)
           ON CONFLICT (id) DO NOTHING
           RETURNING *`,
          [
            effectiveTxId,
            uid,
            txType,
            amountPaisa,
            targetWalletId,
            loan.note || "Synced friend entry",
            loanId,
            occurredAt,
          ],
        );
        if (insertedTx.rows.length === 0) {
          throw new ApiError(409, "Transaction ID conflict");
        }

        return {
          loan: serializeSharedLoan(loan, uid, contactMap),
          wallet: serializeWallet(walletRes.rows[0]),
          transaction: serializeTransaction(insertedTx.rows[0]),
        };
      }

      if (resolution === "expense_logged") {
        // Friend paid a bill on caller's behalf: do NOT touch personal wallets.
        const expenseWalletId = "paid_on_credit";
        const expenseNote = loan.note
          ? `${loan.note} (paid by friend)`
          : "Paid on my behalf (credit)";

        const insertedTx = await client.query<WalletTransactionRow>(
          `INSERT INTO public.wallet_transactions (
             id, owner_uid, type, amount_paisa, wallet_id, category_id,
             note, linked_loan_entry_id, counts_toward_budget, occurred_at
           ) VALUES ($1, $2, 'expense', $3, $4, $5, $6, $7, true, $8)
           ON CONFLICT (id) DO NOTHING
           RETURNING *`,
          [
            effectiveTxId,
            uid,
            amountPaisa,
            expenseWalletId,
            categoryId,
            expenseNote,
            loanId,
            occurredAt,
          ],
        );
        if (insertedTx.rows.length === 0) {
          throw new ApiError(409, "Transaction ID conflict");
        }

        return {
          loan: serializeSharedLoan(loan, uid, contactMap),
          wallet: undefined,
          transaction: serializeTransaction(insertedTx.rows[0]),
        };
      }

      // dismissed
      return {
        loan: serializeSharedLoan(loan, uid, contactMap),
        wallet: undefined,
        transaction: undefined,
      };
    });

    const payload: Record<string, unknown> = { loan: result.loan };
    if (result.wallet !== undefined) payload.wallet = result.wallet;
    if (result.transaction !== undefined) payload.transaction = result.transaction;
    return c.json(payload, 200);
  });

  routes.post("/loans/:id/dispute", async (c) => {
    const { uid } = c.get("user");
    const loanId = assertNonEmptyString(c.req.param("id"), "id", 120);
    const body = await readJsonObject(c.req);

    const reason = assertNonEmptyString(body.reason, "reason", 500);
    const isSharedSynced = assertBoolean(body.isSharedSynced, "isSharedSynced");

    if (isSharedSynced) {
      const updated = await pool.query<SharedLoanRow>(
        `UPDATE public.shared_loans
         SET is_disputed = true, dispute_reason = $1, updated_at = now()
         WHERE id = $2
           AND (participant_a_uid = $3 OR participant_b_uid = $3)
           AND is_deleted = false
         RETURNING *`,
        [reason, loanId, uid],
      );
      if (updated.rows.length === 0) {
        const existing = await pool.query<SharedLoanRow>(
          `SELECT * FROM public.shared_loans WHERE id = $1`,
          [loanId],
        );
        if (existing.rows.length === 0) {
          throw new ApiError(404, "Shared loan not found");
        }
        const row = existing.rows[0];
        if (row.participant_a_uid !== uid && row.participant_b_uid !== uid) {
          throw new ApiError(403, "Forbidden");
        }
        if (row.is_deleted) {
          throw new ApiError(409, "Cannot dispute a deleted loan");
        }
        throw new ApiError(404, "Shared loan not found");
      }

      const contactRes = await pool.query<{ id: string }>(
        `SELECT id FROM public.contacts WHERE owner_uid = $1 AND connection_id = $2`,
        [uid, updated.rows[0].connection_id],
      );
      const map = new Map<string, string>();
      if (contactRes.rows.length > 0) {
        map.set(updated.rows[0].connection_id, contactRes.rows[0].id);
      }
      return c.json(
        { loan: serializeSharedLoan(updated.rows[0], uid, map) },
        200,
      );
    }

    const updated = await pool.query<LocalLoanRow>(
      `UPDATE public.local_loans
       SET is_disputed = true, dispute_reason = $1, updated_at = now()
       WHERE id = $2 AND owner_uid = $3 AND is_deleted = false
       RETURNING *`,
      [reason, loanId, uid],
    );
    if (updated.rows.length === 0) {
      const existing = await pool.query<LocalLoanRow>(
        `SELECT * FROM public.local_loans WHERE id = $1`,
        [loanId],
      );
      if (existing.rows.length === 0) {
        throw new ApiError(404, "Local loan not found");
      }
      const row = existing.rows[0];
      if (row.owner_uid !== uid) {
        throw new ApiError(403, "Forbidden");
      }
      if (row.is_deleted) {
        throw new ApiError(409, "Cannot dispute a deleted loan");
      }
      throw new ApiError(404, "Local loan not found");
    }

    return c.json({ loan: serializeLocalLoan(updated.rows[0]) }, 200);
  });

  routes.post("/loans/:id/delete", async (c) => {
    const { uid } = c.get("user");
    const loanId = assertNonEmptyString(c.req.param("id"), "id", 120);
    const body = await readJsonObject(c.req);
    const isSharedSynced = assertBoolean(body.isSharedSynced, "isSharedSynced");

    const serializedLoan = await withTransaction(pool, async (client) => {
      if (isSharedSynced) {
        const contactMap = await fetchContactIdByConnectionMap(client, uid);
        const softDeleted = await client.query<SharedLoanRow>(
          `UPDATE public.shared_loans
           SET is_deleted = true, updated_at = now()
           WHERE id = $1
             AND (participant_a_uid = $2 OR participant_b_uid = $2)
             AND is_deleted = false
           RETURNING *`,
          [loanId, uid],
        );

        if (softDeleted.rows.length === 0) {
          const existing = await client.query<SharedLoanRow>(
            `SELECT * FROM public.shared_loans WHERE id = $1`,
            [loanId],
          );
          if (existing.rows.length === 0) {
            throw new ApiError(404, "Shared loan not found");
          }
          const row = existing.rows[0];
          if (row.participant_a_uid !== uid && row.participant_b_uid !== uid) {
            throw new ApiError(403, "Forbidden");
          }
          // Already soft-deleted: idempotent return with NO double wallet reversal
          return serializeSharedLoan(row, uid, contactMap);
        }

        const loan = softDeleted.rows[0];
        const owners = [loan.participant_a_uid, loan.participant_b_uid];
        await reverseAndDeleteLinkedLoanTransactions(client, loanId, owners);
        return serializeSharedLoan(loan, uid, contactMap);
      }

      const softDeleted = await client.query<LocalLoanRow>(
        `UPDATE public.local_loans
         SET is_deleted = true, updated_at = now()
         WHERE id = $1 AND owner_uid = $2 AND is_deleted = false
         RETURNING *`,
        [loanId, uid],
      );

      if (softDeleted.rows.length === 0) {
        const existing = await client.query<LocalLoanRow>(
          `SELECT * FROM public.local_loans WHERE id = $1`,
          [loanId],
        );
        if (existing.rows.length === 0) {
          throw new ApiError(404, "Local loan not found");
        }
        const row = existing.rows[0];
        if (row.owner_uid !== uid) {
          throw new ApiError(403, "Forbidden");
        }
        // Already soft-deleted: idempotent return with NO double wallet reversal
        return serializeLocalLoan(row);
      }

      const loan = softDeleted.rows[0];
      await reverseAndDeleteLinkedLoanTransactions(client, loanId, [uid]);
      return serializeLocalLoan(loan);
    });

    return c.json({ loan: serializedLoan }, 200);
  });

  return routes;
}

async function reverseAndDeleteLinkedLoanTransactions(
  client: QueryableClient,
  loanId: string,
  ownerUids: readonly string[],
): Promise<void> {
  const linkedRes = await client.query<WalletTransactionRow>(
    `SELECT * FROM public.wallet_transactions
     WHERE linked_loan_entry_id = $1 AND owner_uid = ANY($2::uuid[])
     FOR UPDATE`,
    [loanId, ownerUids],
  );

  for (const tx of linkedRes.rows) {
    if (!tx.counts_toward_budget) {
      const amount = toSafeInt(tx.amount_paisa, "amountPaisa");
      let reversalDelta = 0;
      if (tx.type === "loanOut" || tx.type === "repaymentOut") {
        reversalDelta = amount;
      } else if (tx.type === "loanIn" || tx.type === "repaymentIn") {
        reversalDelta = -amount;
      }
      if (reversalDelta !== 0) {
        await client.query(
          `UPDATE public.wallets
           SET balance_paisa = balance_paisa + $1, updated_at = now()
           WHERE owner_uid = $2 AND id = $3`,
          [reversalDelta, tx.owner_uid, tx.wallet_id],
        );
      }
    }
  }

  if (linkedRes.rows.length > 0) {
    await client.query(
      `DELETE FROM public.wallet_transactions
       WHERE linked_loan_entry_id = $1 AND owner_uid = ANY($2::uuid[])`,
      [loanId, ownerUids],
    );
  }
}
