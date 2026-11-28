import { queryOptions } from "@tanstack/react-query";
import { isApiErrorBody } from "@trace/shared";
import type { Category, CreateCategoryInput, UpdateCategoryInput } from "@trace/shared/categories";
import { api } from "@/lib/api-client";

// Categories (issue #19), shared by every feature that shows or picks one.

export class CategoryError extends Error {
  constructor(
    readonly code: string,
    message: string,
    readonly issues: { path: string; message: string }[] = [],
  ) {
    super(message);
  }
}

async function ok<T>(res: { ok: boolean; status: number; json(): Promise<unknown> }): Promise<T> {
  const body: unknown = await res.json().catch(() => null);
  if (res.ok) return body as T;
  if (isApiErrorBody(body)) throw new CategoryError(body.code, body.message, body.issues);
  throw new CategoryError("INTERNAL_ERROR", "Something went wrong. Try again.");
}

export const categoriesQuery = queryOptions({
  queryKey: ["categories"],
  queryFn: async () => (await ok<{ categories: Category[] }>(await api.api.categories.$get())).categories,
  staleTime: 5 * 60_000,
});

export async function createCategory(input: CreateCategoryInput) {
  return ok<Category>(await api.api.categories.$post({ json: input }));
}

export async function updateCategory(id: string, input: UpdateCategoryInput) {
  return ok<Category>(await api.api.categories[":id"].$patch({ param: { id }, json: input }));
}
