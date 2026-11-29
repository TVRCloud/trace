import { queryOptions } from "@tanstack/react-query";
import { isApiErrorBody } from "@trace/shared";
import type { Budget, BudgetMonth, CreateBudgetInput, UpdateBudgetInput } from "@trace/shared/budgets";
import { api } from "@/lib/api-client";

// Budgets (issue #22).

async function ok<T>(res: { ok: boolean; json(): Promise<unknown> }): Promise<T> {
  const body: unknown = await res.json().catch(() => null);
  if (res.ok) return body as T;
  throw new Error(isApiErrorBody(body) ? body.message : "Something went wrong. Try again.");
}

export const budgetsQuery = (month: string) =>
  queryOptions({
    queryKey: ["budgets", month],
    queryFn: async () => ok<BudgetMonth>(await api.api.budgets.$get({ query: { month } })),
  });

export async function createBudget(input: CreateBudgetInput) {
  return ok<Budget>(await api.api.budgets.$post({ json: input }));
}

export async function updateBudget(id: string, input: UpdateBudgetInput) {
  return ok<Budget>(await api.api.budgets[":id"].$patch({ param: { id }, json: input }));
}

export async function deleteBudget(id: string) {
  return ok<{ id: string }>(await api.api.budgets[":id"].$delete({ param: { id } }));
}
