import { queryOptions } from "@tanstack/react-query";
import type { Budget, BudgetMonth, CreateBudgetInput, UpdateBudgetInput } from "@trace/shared/budgets";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// Budgets (issue #22).

export const budgetsQuery = (month: string) =>
  queryOptions({
    queryKey: ["budgets", month],
    queryFn: async () => request<BudgetMonth>(() => api.api.budgets.$get({ query: { month } })),
  });

export async function createBudget(input: CreateBudgetInput) {
  return request<Budget>(() => api.api.budgets.$post({ json: input }), { write: true });
}

/**
 * `base` is the budget's updatedAt the edit started from, sent as
 * X-Base-Updated-At: the API answers 409 CONFLICT with `current` when it
 * changed on another device (ADR 0032). Without it the edit is last-write-wins.
 */
export async function updateBudget(id: string, input: UpdateBudgetInput, base?: number) {
  return request<Budget>(() => api.api.budgets[":id"].$patch({ param: { id }, json: input }, baseOptions(base)), { write: true });
}

export async function deleteBudget(id: string) {
  return request<{ id: string }>(() => api.api.budgets[":id"].$delete({ param: { id } }), { write: true });
}
