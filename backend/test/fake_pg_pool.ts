import type {
  QueryResult,
  QueryRow,
  QueryableClient,
  QueryablePool,
} from "../src/db";

interface NeonAuthUserRecord {
  id: string;
  name: string | null;
  email: string | null;
  image: string | null;
}

interface FakeDbState {
  neonAuthUsers: NeonAuthUserRecord[];
  userProfiles: QueryRow[];
  wallets: QueryRow[];
  walletTransactions: QueryRow[];
  budgetPlans: QueryRow[];
  connections: QueryRow[];
  contacts: QueryRow[];
  sharedLoans: QueryRow[];
  localLoans: QueryRow[];
  oauthHandoffs: QueryRow[];
}

function cloneState(state: FakeDbState): FakeDbState {
  return structuredClone(state);
}

function pgError(code: string, message: string): Error & { code: string } {
  const err = new Error(message) as Error & { code: string };
  err.code = code;
  return err;
}

function asBigIntString(val: unknown): string {
  return String(Math.trunc(Number(val)));
}

function asNullableBigIntString(val: unknown): string | null {
  if (val === null || val === undefined) return null;
  return String(Math.trunc(Number(val)));
}

function asDate(val: unknown): Date {
  if (val instanceof Date) return new Date(val.getTime());
  return new Date(String(val));
}

function normalizeSql(sql: string): string {
  return sql.replace(/\s+/g, " ").trim();
}

export class FakePgPool implements QueryablePool {
  state: FakeDbState = {
    neonAuthUsers: [],
    userProfiles: [],
    wallets: [],
    walletTransactions: [],
    budgetPlans: [],
    connections: [],
    contacts: [],
    sharedLoans: [],
    localLoans: [],
    oauthHandoffs: [],
  };

  seedAuthUser(user: NeonAuthUserRecord): void {
    this.state.neonAuthUsers.push({
      ...user,
      id: user.id.toLowerCase(),
    });
  }

  deleteAuthUser(uid: string): void {
    const id = uid.toLowerCase();
    this.state.neonAuthUsers = this.state.neonAuthUsers.filter(
      (u) => u.id !== id,
    );
    this.state.userProfiles = this.state.userProfiles.filter(
      (u) => u.uid !== id,
    );
    this.state.wallets = this.state.wallets.filter((w) => w.owner_uid !== id);
    this.state.walletTransactions = this.state.walletTransactions.filter(
      (t) => t.owner_uid !== id,
    );
    this.state.budgetPlans = this.state.budgetPlans.filter(
      (b) => b.owner_uid !== id,
    );
    this.state.connections = this.state.connections.filter(
      (c) => c.user_a_uid !== id && c.user_b_uid !== id,
    );
    this.state.contacts = this.state.contacts.filter(
      (c) => c.owner_uid !== id && c.linked_uid !== id,
    );
    this.state.sharedLoans = this.state.sharedLoans.filter(
      (l) => l.participant_a_uid !== id && l.participant_b_uid !== id,
    );
    this.state.localLoans = this.state.localLoans.filter(
      (l) => l.owner_uid !== id,
    );
  }

  async query<T extends QueryRow = QueryRow>(
    text: string,
    values: readonly unknown[] = [],
  ): Promise<QueryResult<T>> {
    return this.executeOnState(this.state, text, values);
  }

  async connect(): Promise<QueryableClient> {
    let txState: FakeDbState | null = null;
    const savepoints = new Map<string, FakeDbState>();

    return {
      query: async <T extends QueryRow = QueryRow>(
        text: string,
        values: readonly unknown[] = [],
      ): Promise<QueryResult<T>> => {
        const sql = normalizeSql(text);
        const upper = sql.toUpperCase();

        if (upper === "BEGIN") {
          txState = cloneState(this.state);
          savepoints.clear();
          return { rows: [], rowCount: 0 };
        }
        if (upper === "COMMIT") {
          if (txState) {
            this.state = txState;
            txState = null;
            savepoints.clear();
          }
          return { rows: [], rowCount: 0 };
        }
        if (upper === "ROLLBACK") {
          txState = null;
          savepoints.clear();
          return { rows: [], rowCount: 0 };
        }
        if (upper.startsWith("SAVEPOINT ")) {
          const name = sql.slice(10).trim();
          savepoints.set(name, cloneState(txState ?? this.state));
          return { rows: [], rowCount: 0 };
        }
        if (upper.startsWith("ROLLBACK TO SAVEPOINT ")) {
          const name = sql.slice(22).trim();
          const snap = savepoints.get(name);
          if (snap) {
            txState = cloneState(snap);
          }
          return { rows: [], rowCount: 0 };
        }
        if (upper.startsWith("RELEASE SAVEPOINT ")) {
          const name = sql.slice(18).trim();
          savepoints.delete(name);
          return { rows: [], rowCount: 0 };
        }

        const active = txState ?? this.state;
        return this.executeOnState(active, text, values);
      },
      release: () => {
        txState = null;
        savepoints.clear();
      },
    };
  }

  private executeOnState<T extends QueryRow>(
    db: FakeDbState,
    rawSql: string,
    params: readonly unknown[],
  ): QueryResult<T> {
    const sql = normalizeSql(rawSql);
    const now = new Date();

    // --- neon_auth."user" ---
    if (sql.startsWith('SELECT id, name, email, image FROM neon_auth."user" WHERE id = $1')) {
      const found = db.neonAuthUsers.filter((u) => u.id === params[0]);
      return { rows: structuredClone(found) as unknown as T[], rowCount: found.length };
    }
    if (sql.startsWith('DELETE FROM neon_auth."user" WHERE id = $1')) {
      const id = String(params[0]).toLowerCase();
      const deleted = db.neonAuthUsers.filter((u) => u.id === id);
      db.neonAuthUsers = db.neonAuthUsers.filter((u) => u.id !== id);
      db.userProfiles = db.userProfiles.filter((u) => u.uid !== id);
      db.wallets = db.wallets.filter((w) => w.owner_uid !== id);
      db.walletTransactions = db.walletTransactions.filter((t) => t.owner_uid !== id);
      db.budgetPlans = db.budgetPlans.filter((b) => b.owner_uid !== id);
      db.connections = db.connections.filter((c) => c.user_a_uid !== id && c.user_b_uid !== id);
      db.contacts = db.contacts.filter((c) => c.owner_uid !== id && c.linked_uid !== id);
      db.sharedLoans = db.sharedLoans.filter((l) => l.participant_a_uid !== id && l.participant_b_uid !== id);
      db.localLoans = db.localLoans.filter((l) => l.owner_uid !== id);
      return { rows: deleted.map((u) => ({ id: u.id })) as unknown as T[], rowCount: deleted.length };
    }
    if (sql.startsWith("DELETE FROM public.user_profiles WHERE uid = $1")) {
      const id = String(params[0]).toLowerCase();
      const before = db.userProfiles.length;
      db.userProfiles = db.userProfiles.filter((u) => u.uid !== id);
      return { rows: [], rowCount: before - db.userProfiles.length };
    }

    // --- public.user_profiles ---
    if (sql.startsWith("SELECT * FROM public.user_profiles WHERE uid = $1")) {
      const found = db.userProfiles.filter((u) => u.uid === params[0]);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.user_profiles WHERE uid IN ($1, $2)")) {
      const found = db.userProfiles.filter(
        (u) => u.uid === params[0] || u.uid === params[1],
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.includes("FROM public.user_profiles WHERE uid = ANY($1)")) {
      const uids = new Set((params[0] as string[]) ?? []);
      const found = db.userProfiles.filter((u) => uids.has(String(u.uid)));
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.includes("FROM public.user_profiles WHERE upper(short_code) = $1")) {
      const code = String(params[0]).toUpperCase();
      const found = db.userProfiles
        .filter((u) => String(u.short_code).toUpperCase() === code)
        .slice(0, 1);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.includes("FROM public.user_profiles WHERE phone_normalized = $1")) {
      const found = db.userProfiles
        .filter((u) => u.phone_normalized === params[0])
        .slice(0, 1);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.user_profiles")) {
      const [uid, display_name, short_code, email, photo_url] = params;
      if (db.userProfiles.some((u) => u.uid === uid)) {
        return { rows: [], rowCount: 0 };
      }
      if (
        db.userProfiles.some(
          (u) =>
            String(u.short_code).toUpperCase() ===
            String(short_code).toUpperCase(),
        )
      ) {
        throw pgError("23505", "duplicate key value violates unique constraint idx_user_profiles_short_code_upper");
      }
      const row: QueryRow = {
        uid,
        display_name,
        short_code: String(short_code).toUpperCase(),
        email: email ?? null,
        phone_normalized: null,
        bkash_number: null,
        nagad_number: null,
        photo_url: photo_url ?? null,
        budget_cycle_start_day: 1,
        default_wallet_id: "wallet_cash",
        nightly_reminder_enabled: true,
        nightly_reminder_hour: 22,
        nightly_reminder_minute: 0,
        onboarding_completed: false,
        created_at: now,
        updated_at: now,
      };
      db.userProfiles.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.user_profiles SET")) {
      const uid = params[0];
      const row = db.userProfiles.find((u) => u.uid === uid);
      if (!row) return { rows: [], rowCount: 0 };

      const setClause = sql.slice(
        sql.indexOf("SET ") + 4,
        sql.indexOf(" WHERE "),
      );
      for (const part of setClause.split(",")) {
        const trimmed = part.trim();
        if (trimmed === "updated_at = now()") {
          row.updated_at = now;
          continue;
        }
        if (trimmed === "onboarding_completed = true") {
          row.onboarding_completed = true;
          continue;
        }
        const match = /^([a-z_]+)\s*=\s*\$(\d+)$/.exec(trimmed);
        if (match) {
          const col = match[1];
          const idx = Number(match[2]) - 1;
          if (col === "short_code") {
            const candidate = String(params[idx]).toUpperCase();
            if (
              db.userProfiles.some(
                (other) =>
                  other.uid !== uid &&
                  String(other.short_code).toUpperCase() === candidate,
              )
            ) {
              throw pgError("23505", "short_code conflict");
            }
          }
          row[col] = params[idx];
        }
      }
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }

    // --- public.wallets ---
    if (sql.startsWith("SELECT id FROM public.wallets WHERE owner_uid = $1 LIMIT 1")) {
      const found = db.wallets.filter((w) => w.owner_uid === params[0]).slice(0, 1);
      return { rows: found.map((w) => ({ id: w.id })) as unknown as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT id FROM public.wallets WHERE owner_uid = $1 AND id = $2")) {
      const found = db.wallets.filter(
        (w) => w.owner_uid === params[0] && w.id === params[1],
      );
      return { rows: found.map((w) => ({ id: w.id })) as unknown as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallets WHERE owner_uid = $1 AND id = $2")) {
      const found = db.wallets.filter(
        (w) => w.owner_uid === params[0] && w.id === params[1],
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallets WHERE owner_uid = $1 AND id IN ($2, $3)")) {
      const found = db.wallets
        .filter(
          (w) =>
            w.owner_uid === params[0] &&
            (w.id === params[1] || w.id === params[2]),
        )
        .sort((a, b) => String(a.id).localeCompare(String(b.id)));
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallets WHERE owner_uid = $1 ORDER BY")) {
      const rank = (id: string) =>
        id === "wallet_cash"
          ? 0
          : id === "wallet_bkash"
            ? 1
            : id === "wallet_nagad"
              ? 2
              : 3;
      const found = db.wallets
        .filter((w) => w.owner_uid === params[0])
        .sort((a, b) => {
          const diff = rank(String(a.id)) - rank(String(b.id));
          if (diff !== 0) return diff;
          const timeDiff =
            asDate(a.created_at).getTime() - asDate(b.created_at).getTime();
          if (timeDiff !== 0) return timeDiff;
          return String(a.id).localeCompare(String(b.id));
        });
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.wallets")) {
      const isUpsert = sql.includes("DO UPDATE");
      let row: QueryRow;
      if (sql.includes("'custom'")) {
        const [owner_uid, id, name, balance_paisa, account_number, custom_color_value] = params;
        row = {
          owner_uid,
          id,
          name,
          type: "custom",
          balance_paisa: asBigIntString(balance_paisa),
          account_number: account_number ?? null,
          custom_color_value: asNullableBigIntString(custom_color_value),
          is_default: false,
          is_archived: false,
          created_at: now,
          updated_at: now,
        };
      } else if (sql.includes("balance_paisa, is_default, is_archived ) VALUES ($1, $2, $3, $4, 0, $5, false)")) {
        const [owner_uid, id, name, type, is_default] = params;
        row = {
          owner_uid,
          id,
          name,
          type,
          balance_paisa: "0",
          account_number: null,
          custom_color_value: null,
          is_default: Boolean(is_default),
          is_archived: false,
          created_at: now,
          updated_at: now,
        };
      } else {
        const [
          owner_uid,
          id,
          name,
          type,
          balance_paisa,
          account_number,
          custom_color_value,
          is_default,
          is_archived,
        ] = params;
        row = {
          owner_uid,
          id,
          name,
          type,
          balance_paisa: asBigIntString(balance_paisa),
          account_number: account_number ?? null,
          custom_color_value: asNullableBigIntString(custom_color_value),
          is_default: Boolean(is_default),
          is_archived: Boolean(is_archived),
          created_at: now,
          updated_at: now,
        };
      }

      const existingIdx = db.wallets.findIndex(
        (w) => w.owner_uid === row.owner_uid && w.id === row.id,
      );
      if (existingIdx >= 0) {
        if (!isUpsert) {
          return { rows: [], rowCount: 0 };
        }
        const prev = db.wallets[existingIdx];
        const updated: QueryRow = {
          ...row,
          created_at: sql.includes("created_at = now()")
              ? now
              : prev.created_at,
          updated_at: now,
        };
        db.wallets[existingIdx] = updated;
        return { rows: [structuredClone(updated) as T], rowCount: 1 };
      }
      db.wallets.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.wallets SET is_default = false")) {
      const uid = params[0];
      let count = 0;
      for (const w of db.wallets) {
        if (w.owner_uid === uid) {
          w.is_default = false;
          w.updated_at = now;
          count++;
        }
      }
      return { rows: [], rowCount: count };
    }
    if (sql.startsWith("UPDATE public.wallets SET is_default = (id = $2)")) {
      const [uid, defaultId] = params;
      let count = 0;
      for (const w of db.wallets) {
        if (w.owner_uid === uid) {
          w.is_default = w.id === defaultId;
          w.updated_at = now;
          count++;
        }
      }
      return { rows: [], rowCount: count };
    }
    if (sql.startsWith("UPDATE public.wallets SET is_default = true")) {
      const [uid, id] = params;
      const w = db.wallets.find((x) => x.owner_uid === uid && x.id === id);
      if (!w) return { rows: [], rowCount: 0 };
      w.is_default = true;
      w.updated_at = now;
      return { rows: [{ id: w.id } as unknown as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.wallets SET balance_paisa = balance_paisa - $1")) {
      const [delta, uid, id] = params;
      const w = db.wallets.find((x) => x.owner_uid === uid && x.id === id);
      if (!w) return { rows: [], rowCount: 0 };
      w.balance_paisa = asBigIntString(Number(w.balance_paisa) - Number(delta));
      w.updated_at = now;
      return { rows: [structuredClone(w) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.wallets SET balance_paisa = balance_paisa + $1")) {
      const [delta, uid, id] = params;
      const w = db.wallets.find((x) => x.owner_uid === uid && x.id === id);
      if (!w) return { rows: [], rowCount: 0 };
      w.balance_paisa = asBigIntString(Number(w.balance_paisa) + Number(delta));
      w.updated_at = now;
      return { rows: [structuredClone(w) as T], rowCount: 1 };
    }

    // --- public.wallet_transactions ---
    if (sql.startsWith("SELECT * FROM public.wallet_transactions WHERE id = $1 AND owner_uid = $2 AND linked_loan_entry_id = $3")) {
      const found = db.walletTransactions.filter(
        (t) =>
          t.id === params[0] &&
          t.owner_uid === params[1] &&
          t.linked_loan_entry_id === params[2],
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallet_transactions WHERE id = $1 AND owner_uid = $2")) {
      const found = db.walletTransactions.filter(
        (t) => t.id === params[0] && t.owner_uid === params[1],
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallet_transactions WHERE id = $1")) {
      const found = db.walletTransactions.filter((t) => t.id === params[0]);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallet_transactions WHERE owner_uid = $1 AND linked_loan_entry_id = $2")) {
      const found = db.walletTransactions
        .filter(
          (t) => t.owner_uid === params[0] && t.linked_loan_entry_id === params[1],
        )
        .sort(
          (a, b) =>
            asDate(b.created_at).getTime() - asDate(a.created_at).getTime(),
        )
        .slice(0, 1);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallet_transactions WHERE linked_loan_entry_id = $1 AND owner_uid = ANY($2::uuid[])")) {
      const owners = params[1] as string[];
      const found = db.walletTransactions.filter(
        (t) =>
          t.linked_loan_entry_id === params[0] &&
          owners.includes(String(t.owner_uid)),
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.wallet_transactions WHERE owner_uid = $1 ORDER BY")) {
      const found = db.walletTransactions
        .filter((t) => t.owner_uid === params[0])
        .sort(
          (a, b) =>
            asDate(b.occurred_at).getTime() - asDate(a.occurred_at).getTime() ||
            asDate(b.created_at).getTime() - asDate(a.created_at).getTime(),
        );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.wallet_transactions")) {
      const id = params[0];
      if (db.walletTransactions.some((t) => t.id === id)) {
        return { rows: [], rowCount: 0 };
      }

      let row: QueryRow;
      if (sql.includes("'expense'") && sql.includes("linked_loan_entry_id")) {
        const [txId, owner_uid, amount_paisa, wallet_id, category_id, note, linked_loan_entry_id, occurred_at] = params;
        row = {
          id: txId,
          owner_uid,
          type: "expense",
          amount_paisa: asBigIntString(amount_paisa),
          wallet_id,
          to_wallet_id: null,
          category_id,
          note,
          linked_loan_entry_id,
          contact_name_snapshot: null,
          counts_toward_budget: true,
          occurred_at: asDate(occurred_at),
          created_at: now,
        };
      } else if (sql.includes("'expense'")) {
        const [txId, owner_uid, amount_paisa, wallet_id, category_id, note, occurred_at] = params;
        row = {
          id: txId,
          owner_uid,
          type: "expense",
          amount_paisa: asBigIntString(amount_paisa),
          wallet_id,
          to_wallet_id: null,
          category_id,
          note,
          linked_loan_entry_id: null,
          contact_name_snapshot: null,
          counts_toward_budget: true,
          occurred_at: asDate(occurred_at),
          created_at: now,
        };
      } else if (sql.includes("'income'")) {
        const [txId, owner_uid, amount_paisa, wallet_id, note, occurred_at] = params;
        row = {
          id: txId,
          owner_uid,
          type: "income",
          amount_paisa: asBigIntString(amount_paisa),
          wallet_id,
          to_wallet_id: null,
          category_id: null,
          note,
          linked_loan_entry_id: null,
          contact_name_snapshot: null,
          counts_toward_budget: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
        };
      } else if (sql.includes("'transfer'")) {
        const [txId, owner_uid, amount_paisa, wallet_id, to_wallet_id, note, occurred_at] = params;
        row = {
          id: txId,
          owner_uid,
          type: "transfer",
          amount_paisa: asBigIntString(amount_paisa),
          wallet_id,
          to_wallet_id,
          category_id: null,
          note,
          linked_loan_entry_id: null,
          contact_name_snapshot: null,
          counts_toward_budget: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
        };
      } else if (sql.includes("'transferFee'")) {
        const [txId, owner_uid, amount_paisa, wallet_id, note, occurred_at] = params;
        row = {
          id: txId,
          owner_uid,
          type: "transferFee",
          amount_paisa: asBigIntString(amount_paisa),
          wallet_id,
          to_wallet_id: null,
          category_id: "fees_charges",
          note,
          linked_loan_entry_id: null,
          contact_name_snapshot: null,
          counts_toward_budget: true,
          occurred_at: asDate(occurred_at),
          created_at: now,
        };
      } else if (sql.includes("contact_name_snapshot")) {
        const [txId, owner_uid, type, amount_paisa, wallet_id, note, linked_loan_entry_id, contact_name_snapshot, occurred_at] = params;
        row = {
          id: txId,
          owner_uid,
          type,
          amount_paisa: asBigIntString(amount_paisa),
          wallet_id,
          to_wallet_id: null,
          category_id: null,
          note,
          linked_loan_entry_id,
          contact_name_snapshot,
          counts_toward_budget: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
        };
      } else {
        const [txId, owner_uid, type, amount_paisa, wallet_id, note, linked_loan_entry_id, occurred_at] = params;
        row = {
          id: txId,
          owner_uid,
          type,
          amount_paisa: asBigIntString(amount_paisa),
          wallet_id,
          to_wallet_id: null,
          category_id: null,
          note,
          linked_loan_entry_id,
          contact_name_snapshot: null,
          counts_toward_budget: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
        };
      }

      db.walletTransactions.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }
    if (sql.startsWith("DELETE FROM public.wallet_transactions WHERE linked_loan_entry_id = $1 AND owner_uid = ANY($2::uuid[])")) {
      const owners = params[1] as string[];
      const before = db.walletTransactions.length;
      db.walletTransactions = db.walletTransactions.filter(
        (t) =>
          !(
            t.linked_loan_entry_id === params[0] &&
            owners.includes(String(t.owner_uid))
          ),
      );
      return { rows: [], rowCount: before - db.walletTransactions.length };
    }

    // --- public.budget_plans ---
    if (sql.startsWith("SELECT * FROM public.budget_plans WHERE owner_uid = $1")) {
      const found = db.budgetPlans
        .filter((b) => b.owner_uid === params[0])
        .sort(
          (a, b) =>
            asDate(b.start_date).getTime() - asDate(a.start_date).getTime(),
        );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.budget_plans")) {
      const isUpsert = sql.includes("DO UPDATE");
      let row: QueryRow;
      if (sql.includes("VALUES ($1, $2, 0, $3, $4, '{}'::jsonb)")) {
        const [owner_uid, cycle_key, start_date, end_date] = params;
        row = {
          owner_uid,
          cycle_key,
          total_limit_paisa: "0",
          start_date: asDate(start_date),
          end_date: asDate(end_date),
          category_limits_paisa: {},
          updated_at: now,
        };
      } else {
        const [owner_uid, cycle_key, total_limit_paisa, start_date, end_date, category_limits_json] = params;
        row = {
          owner_uid,
          cycle_key,
          total_limit_paisa: asBigIntString(total_limit_paisa),
          start_date: asDate(start_date),
          end_date: asDate(end_date),
          category_limits_paisa: JSON.parse(String(category_limits_json)),
          updated_at: now,
        };
      }

      const idx = db.budgetPlans.findIndex(
        (b) => b.owner_uid === row.owner_uid && b.cycle_key === row.cycle_key,
      );
      if (idx >= 0) {
        if (!isUpsert) return { rows: [], rowCount: 0 };
        db.budgetPlans[idx] = row;
        return { rows: [structuredClone(row) as T], rowCount: 1 };
      }
      db.budgetPlans.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }

    // --- public.oauth_handoffs ---
    if (sql.startsWith("CREATE TABLE IF NOT EXISTS public.oauth_handoffs")) {
      return { rows: [], rowCount: 0 };
    }
    if (sql.startsWith("DELETE FROM public.oauth_handoffs WHERE expires_at < now()")) {
      const before = db.oauthHandoffs.length;
      const nowMs = Date.now();
      db.oauthHandoffs = db.oauthHandoffs.filter(
        (h) => asDate(h.expires_at).getTime() >= nowMs,
      );
      return { rows: [], rowCount: before - db.oauthHandoffs.length };
    }
    if (sql.startsWith("DELETE FROM public.oauth_handoffs WHERE attempt_id = $1")) {
      const before = db.oauthHandoffs.length;
      db.oauthHandoffs = db.oauthHandoffs.filter(
        (h) => h.attempt_id !== params[0],
      );
      return { rows: [], rowCount: before - db.oauthHandoffs.length };
    }
    if (sql.startsWith("INSERT INTO public.oauth_handoffs")) {
      const [attempt_id, poll_token_hash, expires_at] = params;
      if (!db.oauthHandoffs.some((h) => h.attempt_id === attempt_id)) {
        db.oauthHandoffs.push({
          attempt_id,
          poll_token_hash,
          verifier: null,
          error_message: null,
          expires_at: asDate(expires_at),
          created_at: now,
        });
      }
      return { rows: [], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.oauth_handoffs SET verifier = $2")) {
      const [attempt_id, verifier] = params;
      const found = db.oauthHandoffs.find(
        (h) => h.attempt_id === attempt_id && asDate(h.expires_at).getTime() > Date.now(),
      );
      if (!found) return { rows: [], rowCount: 0 };
      found.verifier = verifier;
      found.error_message = null;
      return { rows: [structuredClone(found) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.oauth_handoffs SET error_message = $2")) {
      const [attempt_id, error_message] = params;
      const found = db.oauthHandoffs.find(
        (h) => h.attempt_id === attempt_id && asDate(h.expires_at).getTime() > Date.now(),
      );
      if (!found) return { rows: [], rowCount: 0 };
      found.error_message = error_message;
      return { rows: [structuredClone(found) as T], rowCount: 1 };
    }
    if (sql.startsWith("SELECT attempt_id, poll_token_hash, verifier, error_message, expires_at FROM public.oauth_handoffs")) {
      const found = db.oauthHandoffs.filter((h) => h.attempt_id === params[0]);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }

    // --- public.connections ---
    if (sql.startsWith("SELECT id, user_a_uid, user_b_uid FROM public.connections")) {
      const uid = params[0];
      const found = db.connections
        .filter((c) => c.user_a_uid === uid || c.user_b_uid === uid)
        .map((c) => ({
          id: c.id,
          user_a_uid: c.user_a_uid,
          user_b_uid: c.user_b_uid,
        }));
      return { rows: structuredClone(found) as unknown as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.connections")) {
      const [id, user_a_uid, user_b_uid] = params;
      const existing = db.connections.find((c) => c.id === id);
      if (existing) {
        existing.updated_at = now;
        return { rows: [structuredClone(existing) as T], rowCount: 1 };
      }
      const row: QueryRow = {
        id,
        user_a_uid,
        user_b_uid,
        created_at: now,
        updated_at: now,
      };
      db.connections.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }
    if (sql.startsWith("DELETE FROM public.connections WHERE id = $1")) {
      const [connId, uid] = params;
      const before = db.connections.length;
      const matching = db.connections.filter(
        (c) =>
          c.id === connId &&
          (uid === undefined || c.user_a_uid === uid || c.user_b_uid === uid),
      );
      if (matching.length === 0) {
        return { rows: [], rowCount: 0 };
      }
      db.connections = db.connections.filter((c) => c.id !== connId);
      db.contacts = db.contacts.filter((c) => c.connection_id !== connId);
      db.sharedLoans = db.sharedLoans.filter((l) => l.connection_id !== connId);
      return { rows: [], rowCount: before - db.connections.length };
    }

    // --- public.contacts ---
    if (sql.startsWith("SELECT id, connection_id FROM public.contacts WHERE owner_uid = $1 AND connection_id IS NOT NULL")) {
      const found = db.contacts
        .filter((c) => c.owner_uid === params[0] && c.connection_id !== null)
        .map((c) => ({ id: c.id, connection_id: c.connection_id }));
      return { rows: structuredClone(found) as unknown as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT id FROM public.contacts WHERE owner_uid = $1 AND connection_id = $2")) {
      const found = db.contacts
        .filter((c) => c.owner_uid === params[0] && c.connection_id === params[1])
        .map((c) => ({ id: c.id }));
      return { rows: structuredClone(found) as unknown as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.contacts WHERE owner_uid = $1 AND connection_id = $2")) {
      const found = db.contacts.filter(
        (c) => c.owner_uid === params[0] && c.connection_id === params[1],
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.contacts WHERE owner_uid = $1 AND id = $2")) {
      const found = db.contacts.filter(
        (c) => c.owner_uid === params[0] && c.id === params[1],
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.contacts WHERE owner_uid = $1 ORDER BY")) {
      const found = db.contacts
        .filter((c) => c.owner_uid === params[0])
        .sort((a, b) => {
          const pinDiff = Number(Boolean(b.is_pinned)) - Number(Boolean(a.is_pinned));
          if (pinDiff !== 0) return pinDiff;
          return asDate(b.created_at).getTime() - asDate(a.created_at).getTime();
        });
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.contacts")) {
      if (sql.includes("NULL, NULL, NULL")) {
        // Offline contact
        const [owner_uid, id, display_name, phone_normalized, bkash_number, nagad_number, is_pinned, role_tag] = params;
        if (db.contacts.some((c) => c.owner_uid === owner_uid && c.id === id)) {
          return { rows: [], rowCount: 0 };
        }
        const row: QueryRow = {
          owner_uid,
          id,
          display_name,
          phone_normalized: phone_normalized ?? null,
          bkash_number: bkash_number ?? null,
          nagad_number: nagad_number ?? null,
          is_pinned: Boolean(is_pinned),
          linked_uid: null,
          connection_id: null,
          short_code: null,
          role_tag: role_tag ?? null,
          created_at: now,
          updated_at: now,
        };
        db.contacts.push(row);
        return { rows: [structuredClone(row) as T], rowCount: 1 };
      }

      const isUpsert = sql.includes("DO UPDATE");
      const isCallerMetadataUpsert = isUpsert && params.length >= 12;
      let row: QueryRow;
      let explicitRoleOverride: unknown = null;
      if (isCallerMetadataUpsert) {
        const [
          owner_uid,
          id,
          display_name,
          phone_normalized,
          bkash_number,
          nagad_number,
          is_pinned,
          linked_uid,
          connection_id,
          short_code,
          role_tag,
          overrideRole,
        ] = params;
        explicitRoleOverride = overrideRole;
        row = {
          owner_uid,
          id,
          display_name,
          phone_normalized: phone_normalized ?? null,
          bkash_number: bkash_number ?? null,
          nagad_number: nagad_number ?? null,
          is_pinned: Boolean(is_pinned),
          linked_uid,
          connection_id,
          short_code: short_code ?? null,
          role_tag: role_tag ?? null,
          created_at: now,
          updated_at: now,
        };
      } else {
        const [
          owner_uid,
          id,
          display_name,
          phone_normalized,
          bkash_number,
          nagad_number,
          linked_uid,
          connection_id,
          short_code,
        ] = params;
        row = {
          owner_uid,
          id,
          display_name,
          phone_normalized: phone_normalized ?? null,
          bkash_number: bkash_number ?? null,
          nagad_number: nagad_number ?? null,
          is_pinned: true,
          linked_uid,
          connection_id,
          short_code: short_code ?? null,
          role_tag: "Hostel Mate",
          created_at: now,
          updated_at: now,
        };
      }

      const existingIdx = db.contacts.findIndex(
        (c) =>
          c.owner_uid === row.owner_uid &&
          ((row.connection_id !== null && c.connection_id === row.connection_id) ||
            c.id === row.id),
      );
      if (existingIdx >= 0) {
        if (!isUpsert) return { rows: [], rowCount: 0 };
        const prev = db.contacts[existingIdx];
        const updated: QueryRow = {
          ...prev,
          display_name: row.display_name,
          phone_normalized: row.phone_normalized,
          bkash_number: row.bkash_number,
          nagad_number: row.nagad_number,
          short_code: row.short_code,
          is_pinned: isCallerMetadataUpsert
            ? Boolean(prev.is_pinned) || Boolean(row.is_pinned)
            : Boolean(prev.is_pinned),
          role_tag: isCallerMetadataUpsert
            ? explicitRoleOverride ?? prev.role_tag ?? row.role_tag
            : prev.role_tag ?? row.role_tag,
          updated_at: now,
        };
        db.contacts[existingIdx] = updated;
        return { rows: [structuredClone(updated) as T], rowCount: 1 };
      }
      db.contacts.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.contacts SET is_pinned = $1")) {
      const [isPinned, uid, id] = params;
      const found = db.contacts.find(
        (c) => c.owner_uid === uid && c.id === id,
      );
      if (!found) return { rows: [], rowCount: 0 };
      found.is_pinned = Boolean(isPinned);
      found.updated_at = now;
      return { rows: [structuredClone(found) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.contacts SET ")) {
      const [uid, id] = params;
      const found = db.contacts.find(
        (c) => c.owner_uid === uid && c.id === id,
      );
      if (!found) return { rows: [], rowCount: 0 };
      const setClause = sql.slice(
        sql.indexOf("SET ") + 4,
        sql.indexOf(" WHERE "),
      );
      for (const part of setClause.split(",")) {
        const trimmed = part.trim();
        if (trimmed === "updated_at = now()") {
          found.updated_at = now;
          continue;
        }
        const match = /^([a-z_]+)\s*=\s*\$(\d+)$/.exec(trimmed);
        if (match) {
          const col = match[1];
          const idx = Number(match[2]) - 1;
          found[col] = params[idx];
        }
      }
      return { rows: [structuredClone(found) as T], rowCount: 1 };
    }
    if (sql.startsWith("DELETE FROM public.contacts WHERE owner_uid = $1 AND id = $2")) {
      const [uid, id] = params;
      const before = db.contacts.length;
      db.contacts = db.contacts.filter(
        (c) => !(c.owner_uid === uid && c.id === id),
      );
      db.localLoans = db.localLoans.filter(
        (l) => !(l.owner_uid === uid && l.contact_id === id),
      );
      return { rows: [], rowCount: before - db.contacts.length };
    }

    // --- public.shared_loans ---
    if (sql.startsWith("SELECT * FROM public.shared_loans WHERE connection_id = $1 AND is_deleted = false")) {
      const found = db.sharedLoans.filter(
        (l) => l.connection_id === params[0] && l.is_deleted === false,
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.shared_loans WHERE id = $1")) {
      const found = db.sharedLoans.filter((l) => l.id === params[0]);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.shared_loans WHERE participant_a_uid = $1 OR participant_b_uid = $1")) {
      const found = db.sharedLoans
        .filter(
          (l) =>
            l.participant_a_uid === params[0] ||
            l.participant_b_uid === params[0],
        )
        .sort(
          (a, b) =>
            asDate(b.occurred_at).getTime() - asDate(a.occurred_at).getTime() ||
            asDate(b.created_at).getTime() - asDate(a.created_at).getTime(),
        );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.shared_loans")) {
      const id = params[0];
      if (db.sharedLoans.some((l) => l.id === id)) {
        return { rows: [], rowCount: 0 };
      }
      let row: QueryRow;
      if (sql.includes("'loan'")) {
        const [
          loanId,
          connection_id,
          participant_a_uid,
          participant_b_uid,
          lender_uid,
          borrower_uid,
          created_by_uid,
          counterparty_uid,
          amount_paisa,
          note,
          creator_wallet_id,
          occurred_at,
        ] = params;
        row = {
          id: loanId,
          connection_id,
          participant_a_uid,
          participant_b_uid,
          lender_uid,
          borrower_uid,
          created_by_uid,
          counterparty_uid,
          entry_type: "loan",
          amount_paisa: asBigIntString(amount_paisa),
          note,
          creator_wallet_id: creator_wallet_id ?? null,
          counterparty_resolution: "pending",
          is_disputed: false,
          dispute_reason: null,
          is_deleted: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
          updated_at: now,
        };
      } else {
        const [
          loanId,
          connection_id,
          participant_a_uid,
          participant_b_uid,
          lender_uid,
          borrower_uid,
          created_by_uid,
          counterparty_uid,
          entry_type,
          amount_paisa,
          note,
          creator_wallet_id,
          occurred_at,
        ] = params;
        row = {
          id: loanId,
          connection_id,
          participant_a_uid,
          participant_b_uid,
          lender_uid,
          borrower_uid,
          created_by_uid,
          counterparty_uid,
          entry_type,
          amount_paisa: asBigIntString(amount_paisa),
          note,
          creator_wallet_id: creator_wallet_id ?? null,
          counterparty_resolution: "pending",
          is_disputed: false,
          dispute_reason: null,
          is_deleted: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
          updated_at: now,
        };
      }
      db.sharedLoans.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.shared_loans SET counterparty_resolution = $1")) {
      const [resolution, loanId, uid] = params;
      const loan = db.sharedLoans.find(
        (l) =>
          l.id === loanId &&
          l.counterparty_uid === uid &&
          l.counterparty_resolution === "pending" &&
          l.is_deleted === false,
      );
      if (!loan) return { rows: [], rowCount: 0 };
      loan.counterparty_resolution = resolution;
      loan.updated_at = now;
      return { rows: [structuredClone(loan) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.shared_loans SET is_disputed = true")) {
      const [reason, loanId, uid] = params;
      const loan = db.sharedLoans.find(
        (l) =>
          l.id === loanId &&
          (l.participant_a_uid === uid || l.participant_b_uid === uid) &&
          l.is_deleted === false,
      );
      if (!loan) return { rows: [], rowCount: 0 };
      loan.is_disputed = true;
      loan.dispute_reason = reason;
      loan.updated_at = now;
      return { rows: [structuredClone(loan) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.shared_loans SET is_deleted = true")) {
      const [loanId, uid] = params;
      const loan = db.sharedLoans.find(
        (l) =>
          l.id === loanId &&
          (l.participant_a_uid === uid || l.participant_b_uid === uid) &&
          l.is_deleted === false,
      );
      if (!loan) return { rows: [], rowCount: 0 };
      loan.is_deleted = true;
      loan.updated_at = now;
      return { rows: [structuredClone(loan) as T], rowCount: 1 };
    }

    // --- public.local_loans ---
    if (sql.startsWith("SELECT * FROM public.local_loans WHERE id = $1")) {
      const found = db.localLoans.filter((l) => l.id === params[0]);
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.local_loans WHERE owner_uid = $1 AND contact_id = $2 AND is_deleted = false")) {
      const found = db.localLoans.filter(
        (l) =>
          l.owner_uid === params[0] &&
          l.contact_id === params[1] &&
          l.is_deleted === false,
      );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("SELECT * FROM public.local_loans WHERE owner_uid = $1")) {
      const found = db.localLoans
        .filter((l) => l.owner_uid === params[0])
        .sort(
          (a, b) =>
            asDate(b.occurred_at).getTime() - asDate(a.occurred_at).getTime() ||
            asDate(b.created_at).getTime() - asDate(a.created_at).getTime(),
        );
      return { rows: structuredClone(found) as T[], rowCount: found.length };
    }
    if (sql.startsWith("INSERT INTO public.local_loans")) {
      const id = params[0];
      if (db.localLoans.some((l) => l.id === id)) {
        return { rows: [], rowCount: 0 };
      }
      let row: QueryRow;
      if (sql.includes("'loan'")) {
        const [
          loanId,
          owner_uid,
          contact_id,
          lender_id,
          borrower_id,
          created_by_uid,
          amount_paisa,
          note,
          creator_wallet_id,
          occurred_at,
        ] = params;
        row = {
          id: loanId,
          owner_uid,
          contact_id,
          lender_id,
          borrower_id,
          created_by_uid,
          entry_type: "loan",
          amount_paisa: asBigIntString(amount_paisa),
          note,
          creator_wallet_id: creator_wallet_id ?? null,
          is_disputed: false,
          dispute_reason: null,
          is_deleted: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
          updated_at: now,
        };
      } else {
        const [
          loanId,
          owner_uid,
          contact_id,
          lender_id,
          borrower_id,
          created_by_uid,
          entry_type,
          amount_paisa,
          note,
          creator_wallet_id,
          occurred_at,
        ] = params;
        row = {
          id: loanId,
          owner_uid,
          contact_id,
          lender_id,
          borrower_id,
          created_by_uid,
          entry_type,
          amount_paisa: asBigIntString(amount_paisa),
          note,
          creator_wallet_id: creator_wallet_id ?? null,
          is_disputed: false,
          dispute_reason: null,
          is_deleted: false,
          occurred_at: asDate(occurred_at),
          created_at: now,
          updated_at: now,
        };
      }
      db.localLoans.push(row);
      return { rows: [structuredClone(row) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.local_loans SET is_disputed = true")) {
      const [reason, loanId, uid] = params;
      const loan = db.localLoans.find(
        (l) => l.id === loanId && l.owner_uid === uid && l.is_deleted === false,
      );
      if (!loan) return { rows: [], rowCount: 0 };
      loan.is_disputed = true;
      loan.dispute_reason = reason;
      loan.updated_at = now;
      return { rows: [structuredClone(loan) as T], rowCount: 1 };
    }
    if (sql.startsWith("UPDATE public.local_loans SET is_deleted = true")) {
      const [loanId, uid] = params;
      const loan = db.localLoans.find(
        (l) => l.id === loanId && l.owner_uid === uid && l.is_deleted === false,
      );
      if (!loan) return { rows: [], rowCount: 0 };
      loan.is_deleted = true;
      loan.updated_at = now;
      return { rows: [structuredClone(loan) as T], rowCount: 1 };
    }

    throw new Error(`FakePgPool: unhandled SQL: ${sql}`);
  }
}
