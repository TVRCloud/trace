import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Category, CreateCategoryInput, UpdateCategoryInput } from "@trace/shared/categories";
import { toast } from "sonner";
import { categoriesQuery, createCategory, updateCategory } from "@/lib/categories";

/** Add, change, archive (with Undo) and restore categories; the list updates from the answers. */
export function useCategoryActions() {
  const queryClient = useQueryClient();
  const put = (category: Category) =>
    queryClient.setQueryData(categoriesQuery.queryKey, (list) =>
      list?.some((c) => c.id === category.id) ? list.map((c) => (c.id === category.id ? category : c)) : [...(list ?? []), category],
    );

  const create = useMutation({ mutationFn: (input: CreateCategoryInput) => createCategory(input), onSuccess: put });
  const update = useMutation({
    mutationFn: ({ id, input }: { id: string; input: UpdateCategoryInput }) => updateCategory(id, input),
    onSuccess: put,
    onError: (error) => toast.error(error.message),
  });

  return {
    create,
    update,
    archive: (category: Category) =>
      update.mutate(
        { id: category.id, input: { archived: true } },
        { onSuccess: () => toast(`Archived ${category.name}`, { action: { label: "Undo", onClick: () => update.mutate({ id: category.id, input: { archived: false } }) } }) },
      ),
    restore: (category: Category) => update.mutate({ id: category.id, input: { archived: false } }),
  };
}
