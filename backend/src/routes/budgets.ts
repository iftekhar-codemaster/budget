import { Hono } from "hono";
import type { AuthEnv } from "../auth";
import type { QueryablePool } from "../db";
import {
  ApiError,
  assertIsoTimestamp,
  assertNonEmptyString,
  assertNonNegativeInt,
  readJsonObject,
} from "../errors";
import { serializeBudgetPlan, type BudgetPlanRow } from "../serializers";
import { parseCategoryLimits } from "./helpers";

export function createBudgetRoutes(pool: QueryablePool): Hono<AuthEnv> {
  const routes = new Hono<AuthEnv>();

  routes.put("/budgets/:cycleKey", async (c) => {
    const { uid } = c.get("user");
    const cycleKey = assertNonEmptyString(
      c.req.param("cycleKey"),
      "cycleKey",
      32,
    );
    const body = await readJsonObject(c.req);

    const totalLimitPaisa = assertNonNegativeInt(
      body.totalLimitPaisa,
      "totalLimitPaisa",
    );
    const startDate = assertIsoTimestamp(body.startDate, "startDate");
    const endDate = assertIsoTimestamp(body.endDate, "endDate");
    if (endDate.getTime() < startDate.getTime()) {
      throw new ApiError(400, "endDate must be >= startDate");
    }
    const categoryLimitsPaisa = parseCategoryLimits(body.categoryLimitsPaisa);

    const res = await pool.query<BudgetPlanRow>(
      `INSERT INTO public.budget_plans (
         owner_uid, cycle_key, total_limit_paisa, start_date, end_date,
         category_limits_paisa, updated_at
       ) VALUES ($1, $2, $3, $4, $5, $6::jsonb, now())
       ON CONFLICT (owner_uid, cycle_key) DO UPDATE SET
         total_limit_paisa = EXCLUDED.total_limit_paisa,
         start_date = EXCLUDED.start_date,
         end_date = EXCLUDED.end_date,
         category_limits_paisa = EXCLUDED.category_limits_paisa,
         updated_at = now()
       RETURNING *`,
      [
        uid,
        cycleKey,
        totalLimitPaisa,
        startDate,
        endDate,
        JSON.stringify(categoryLimitsPaisa),
      ],
    );

    return c.json({ budgetPlan: serializeBudgetPlan(res.rows[0]) }, 200);
  });

  return routes;
}
