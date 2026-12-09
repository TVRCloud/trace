import { queryOptions } from "@tanstack/react-query";
import { isApiErrorBody } from "@trace/shared";
import type { RecurringSeries, CreateRecurringInput, UpdateRecurringInput } from "@trace/shared/recurring";
import type { Transaction } from "@trace/shared/transactions";
import { api } from "@/lib/api-client";

// Recurring transactions and bills (issue #41), shared by the Bills page and Overview.

export class RecurringError extends Error {
  constructor(
    readonly code: string,
    message: string,
    readonly issues: { path: string; message: string }[] = [],
  ) {
    super(message);
  }
}

async function ok<T>(res: { ok: boolean; json(): Promise<unknown> }): Promise<T> {
  const body: unknown = await res.json().catch(() => null);
  if (res.ok) return body as T;
  if (isApiErrorBody(body)) throw new RecurringError(body.code, body.message, body.issues);
  throw new RecurringError("INTERNAL_ERROR", "Something went wrong. Try again.");
}

/** Every series, soonest due first, ended last. */
export const recurringQuery = queryOptions({
  queryKey: ["recurring"],
  queryFn: async () => (await ok<{ items: RecurringSeries[] }>(await api.api.recurring.$get())).items,
});

export async function createRecurring(input: CreateRecurringInput) {
  return ok<RecurringSeries>(await api.api.recurring.$post({ json: input }));
}

export async function updateRecurring(id: string, input: UpdateRecurringInput) {
  return ok<RecurringSeries>(await api.api.recurring[":id"].$patch({ param: { id }, json: input }));
}

export async function deleteRecurring(id: string) {
  const res = await api.api.recurring[":id"].$delete({ param: { id } });
  if (!res.ok) await ok<never>(res);
}

/** Adds the next occurrence now. */
export async function postRecurring(id: string) {
  return ok<{ transaction: Transaction | null; series: RecurringSeries }>(await api.api.recurring[":id"].post.$post({ param: { id } }));
}

export async function skipRecurring(id: string) {
  return ok<RecurringSeries>(await api.api.recurring[":id"].skip.$post({ param: { id } }));
}
