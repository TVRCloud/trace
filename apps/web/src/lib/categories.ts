import { queryOptions } from "@tanstack/react-query";
import type { Category, CreateCategoryInput, UpdateCategoryInput } from "@trace/shared/categories";
import { api } from "@/lib/api-client";
import { baseOptions, request } from "@/lib/request";

// Categories (issue #19), shared by every feature that shows or picks one.

export const categoriesQuery = queryOptions({
  queryKey: ["categories"],
  queryFn: async () => (await request<{ categories: Category[] }>(() => api.api.categories.$get())).categories,
  staleTime: 5 * 60_000,
});

export async function createCategory(input: CreateCategoryInput) {
  return request<Category>(() => api.api.categories.$post({ json: input }), { write: true });
}

/** `base` is the category's updatedAt the edit started from, sent as X-Base-Updated-At (409 CONFLICT with `current` when it changed elsewhere). */
export async function updateCategory(id: string, input: UpdateCategoryInput, base?: number) {
  return request<Category>(() => api.api.categories[":id"].$patch({ param: { id }, json: input }, baseOptions(base)), { write: true });
}
