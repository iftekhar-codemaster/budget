import { defaultVerifyNeonJwt } from "./auth";
import { createApp } from "./app";
import { getPool, type QueryablePool } from "./db";

// Lazy pool proxy ensures the real module-scope pg.Pool + attachDatabasePool(pool)
// is initialized once on first request in Neon Functions without crashing unit-test imports.
const lazyProductionPool: QueryablePool = {
  query(text, values) {
    return getPool().query(text, values as unknown[]);
  },
  connect() {
    return getPool().connect();
  },
};

const app = createApp({
  pool: lazyProductionPool,
  verifyToken: defaultVerifyNeonJwt,
});

export default app;
