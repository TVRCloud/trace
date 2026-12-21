import { queryOptions } from "@tanstack/react-query";
import type { ResolveCaptureInput, ReviewInbox } from "@trace/shared/captures";
import type { Transaction } from "@trace/shared/transactions";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

// The Review inbox (ADR 0025).

export const reviewQuery = queryOptions({
  queryKey: ["review"],
  queryFn: async () => request<ReviewInbox>(() => api.api.review.$get()),
  // Captures arrive from the phone: show them when the person comes back to the tab.
  refetchOnWindowFocus: true,
});

/** The badge: how many wait in Review. Refetched when the tab is focused again and every 5 minutes while open, and after changes. */
export const reviewCountsQuery = queryOptions({
  queryKey: ["review", "counts"],
  queryFn: async () => request<{ needsReview: number; couldntMatch: number }>(() => api.api.review.counts.$get()),
  staleTime: 2 * 60_000,
  refetchOnWindowFocus: true,
  refetchInterval: 5 * 60_000,
});

export async function confirmPayment(id: string, remember: boolean) {
  return request<{ id: string; transaction: Transaction }>(() => api.api.review.transactions[":id"].confirm.$post({ param: { id }, json: { remember } }), { write: true });
}

/** The Undo of a confirm: the payment goes back to waiting in Review. */
export async function unconfirmPayment(id: string) {
  return request<{ id: string; transaction: Transaction }>(() => api.api.review.transactions[":id"].unconfirm.$post({ param: { id } }), { write: true });
}

export async function confirmEverything() {
  return request<{ confirmed: number; ids: string[] }>(() => api.api.review["confirm-all"].$post(), { write: true });
}

export async function resolveCapture(id: string, input: ResolveCaptureInput) {
  return request<Record<string, unknown>>(() => api.api.review.captures[":id"].resolve.$post({ param: { id }, json: input }), { write: true });
}

export async function discardCapture(id: string) {
  return request<{ id: string }>(() => api.api.review.captures[":id"].$delete({ param: { id } }), { write: true });
}
