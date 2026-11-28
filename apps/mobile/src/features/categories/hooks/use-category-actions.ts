import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Category, CreateCategoryInput, UpdateCategoryInput } from "@trace/shared/categories";
import { categoriesQuery, createCategory, updateCategory } from "@/lib/categories";

/** Add and change categories; the cached list updates from the server's answers. */
export function useCategoryActions() {
  const queryClient = useQueryClient();
  const put = (category: Category) =>
    queryClient.setQueryData(categoriesQuery.queryKey, (list) =>
      list?.some((c) => c.id === category.id) ? list.map((c) => (c.id === category.id ? category : c)) : [...(list ?? []), category],
    );
  return {
    create: useMutation({ mutationFn: (input: CreateCategoryInput) => createCategory(input), onSuccess: put }),
    update: useMutation({ mutationFn: ({ id, input }: { id: string; input: UpdateCategoryInput }) => updateCategory(id, input), onSuccess: put }),
  };
}
