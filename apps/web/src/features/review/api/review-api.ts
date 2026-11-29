import { queryOptions } from "@tanstack/react-query";
import { isApiErrorBody } from "@trace/shared";
import type { ResolveCaptureInput, ReviewInbox } from "@trace/shared/captures";
import { api } from "@/lib/api-client";

// The Review inbox (ADR 0025).

async function ok<T>(res: { ok: boolean; json(): Promise<unknown> }): Promise<T> {
  const body: unknown = await res.json().catch(() => null);
  if (res.ok) return body as T;
  throw new Error(isApiErrorBody(body) ? body.message : "Something went wrong. Try again.");
}

export const reviewQuery = queryOptions({
  queryKey: ["review"],
  queryFn: async () => ok<ReviewInbox>(await api.api.review.$get()),
});

/** The badge: how many wait in Review. Refreshed every few minutes and after changes. */
export const reviewCountsQuery = queryOptions({
  queryKey: ["review", "counts"],
  queryFn: async () => ok<{ needsReview: number; couldntMatch: number }>(await api.api.review.counts.$get()),
  staleTime: 2 * 60_000,
});

export async function confirmPayment(id: string, remember: boolean) {
  return ok<{ id: string }>(await api.api.review.transactions[":id"].confirm.$post({ param: { id }, json: { remember } }));
}

export async function confirmEverything() {
  return ok<{ confirmed: number }>(await api.api.review["confirm-all"].$post());
}

export async function resolveCapture(id: string, input: ResolveCaptureInput) {
  return ok<Record<string, unknown>>(await api.api.review.captures[":id"].resolve.$post({ param: { id }, json: input }));
}

export async function discardCapture(id: string) {
  return ok<{ id: string }>(await api.api.review.captures[":id"].$delete({ param: { id } }));
}
