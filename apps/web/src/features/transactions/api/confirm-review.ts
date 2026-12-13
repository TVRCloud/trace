import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

/** Confirms a captured payment waiting in Review (ADR 0025), from its detail; the category is not remembered. */
export async function confirmReview(id: string) {
  return request<{ id: string }>(() => api.api.review.transactions[":id"].confirm.$post({ param: { id }, json: { remember: false } }), { write: true });
}
