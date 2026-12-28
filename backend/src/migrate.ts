import { existsSync } from "node:fs";
import { readFile } from "node:fs/promises";
import { resolve } from "node:path";
import pg from "pg";

async function runMigration(): Promise<void> {
  if (!process.env.DATABASE_URL_UNPOOLED) {
    const envLocalPath = resolve(process.cwd(), ".env.local");
    if (existsSync(envLocalPath) && typeof process.loadEnvFile === "function") {
      process.loadEnvFile(envLocalPath);
    }
  }

  const connectionString = process.env.DATABASE_URL_UNPOOLED;
  if (!connectionString) {
    console.error("Migration aborted: DATABASE_URL_UNPOOLED is not set.");
    process.exitCode = 1;
    return;
  }

  const sqlPath = resolve(
    process.cwd(),
    "backend/migrations/001_initial_schema.sql",
  );
  const sql = await readFile(sqlPath, "utf8");

  const client = new pg.Client({ connectionString });
  await client.connect();
  try {
    // 001_initial_schema.sql already wraps all statements in BEGIN; ... COMMIT;
    await client.query(sql);
    console.log(
      "Migration applied cleanly: backend/migrations/001_initial_schema.sql",
    );
  } catch (err: unknown) {
    await client.query("ROLLBACK").catch(() => {});
    const message = err instanceof Error ? err.message : "Unknown error";
    const code =
      typeof err === "object" && err !== null && "code" in err
        ? String((err as { code?: unknown }).code ?? "")
        : "";
    console.error(
      `Migration failed${code ? ` [${code}]` : ""}: ${message}`,
    );
    process.exitCode = 1;
  } finally {
    await client.end();
  }
}

await runMigration();
