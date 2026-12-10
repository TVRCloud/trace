import { queryOptions } from "@tanstack/react-query";
import type { RecurringSeries, CreateRecurringInput, UpdateRecurringInput } from "@trace/shared/recurring";
import type { Transaction } from "@trace/shared/transactions";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// Recurring transactions and bills (issue #41), shared by the Bills page and Overview.

/** Every series, soonest due first, ended last. */
export const recurringQuery = queryOptions({
  queryKey: ["recurring"],
  queryFn: async () => (await request<{ items: RecurringSeries[] }>(() => api.api.recurring.$get())).items,
});

export async function createRecurring(input: CreateRecurringInput) {
  return request<RecurringSeries>(() => api.api.recurring.$post({ json: input }), { write: true });
}

/** `base` is the series' updatedAt the edit started from: the API answers 409 CONFLICT when it changed elsewhere. */
export async function updateRecurring(id: string, input: UpdateRecurringInput, base?: number) {
  return request<RecurringSeries>(() => api.api.recurring[":id"].$patch({ param: { id }, json: input }, baseOptions(base)), { write: true });
}

export async function deleteRecurring(id: string) {
  await request<unknown>(() => api.api.recurring[":id"].$delete({ param: { id } }), { write: true });
}

/** Adds the next occurrence now. */
export async function postRecurring(id: string) {
  return request<{ transaction: Transaction | null; series: RecurringSeries }>(() => api.api.recurring[":id"].post.$post({ param: { id } }), { write: true });
}

export async function skipRecurring(id: string) {
  // Not retried by itself: a second skip after a lost answer would skip the next date too.
  return request<RecurringSeries>(() => api.api.recurring[":id"].skip.$post({ param: { id } }));
}
