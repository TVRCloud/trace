import { queryOptions } from "@tanstack/react-query";
import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import type { MoneyPlan as PlanMonth } from "@trace/shared/money-plan";
import type { SetBucketsInput } from "@trace/shared/money-plan-schemas";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// The money plan (ADR 0036): one request for the Plan screen, and the setup
// sheet's writes. Shared because Overview, Plan and Settings all open the
// setup sheet and the breakdown.

/** The month's plan and its budgets. Its key starts with "plan" so every money write can refresh it. */
export const planQuery = (month: string) =>
  queryOptions({
    queryKey: ["plan", month],
    queryFn: async () => request<PlanMonth>(() => api.api.plan.$get({ query: { month } })),
  });

/** The setup's category list in one write (only categories whose bucket moved), plus the defaults it may add. */
export async function setBuckets(input: SetBucketsInput) {
  return request<{ categories: Category[] }>(() => api.api.categories.buckets.$put({ json: input }), { write: true });
}

/** Turns "Counts as savings" on or off for one account. `base` is its updatedAt (409 when it changed elsewhere). */
export async function setCountsAsSavings(id: string, countsAsSavings: boolean, base?: number) {
  return request<Account>(() => api.api.accounts[":id"].$patch({ param: { id }, json: { countsAsSavings } }, baseOptions(base)), { write: true });
}

/** Every query a plan input moves: the plan, Overview's card, the weekly review's line and the inputs themselves. */
export const PLAN_KEYS = [["plan"], ["overview"], ["weekly-review"], ["settings"], ["categories"], ["accounts"]] as const;
