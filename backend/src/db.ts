import { attachDatabasePool } from "@neon/functions";
import { Pool } from "pg";

export type QueryRow = Record<string, unknown>;

export interface QueryResult<T extends QueryRow = QueryRow> {
  rows: T[];
  rowCount: number | null;
}

export interface QueryableClient {
  query<T extends QueryRow = QueryRow>(
    text: string,
    values?: readonly unknown[],
  ): Promise<QueryResult<T>>;
  release(err?: Error | boolean): void;
}

export interface QueryablePool {
  query<T extends QueryRow = QueryRow>(
    text: string,
    values?: readonly unknown[],
  ): Promise<QueryResult<T>>;
  connect(): Promise<QueryableClient>;
}

let sharedPool: Pool | null = null;

export function getPool(): Pool {
  if (!sharedPool) {
    const connectionString = process.env.DATABASE_URL;
    if (!connectionString) {
      throw new Error("DATABASE_URL environment variable is required");
    }
    sharedPool = new Pool({
      connectionString,
      max: 5,
    });
    attachDatabasePool(sharedPool);
  }
  return sharedPool;
}

export async function withTransaction<T>(
  pool: QueryablePool,
  fn: (client: QueryableClient) => Promise<T>,
): Promise<T> {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const result = await fn(client);
    await client.query("COMMIT");
    return result;
  } catch (err) {
    try {
      await client.query("ROLLBACK");
    } catch {
      // Ignore rollback failure so the original error propagates cleanly.
    }
    throw err;
  } finally {
    client.release();
  }
}
