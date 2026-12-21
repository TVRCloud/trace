import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Category, CreateCategoryInput, UpdateCategoryInput } from "@trace/shared/categories";
import { toast } from "sonner";
import { describeError } from "@/lib/api-error";
import { categoriesQuery, createCategory, updateCategory } from "@/lib/categories";

/** Add, change, archive (with Undo) and restore categories; the list updates from the answers. */
export function useCategoryActions() {
  const queryClient = useQueryClient();
  const put = (category: Category) => {
    queryClient.setQueryData(categoriesQuery.queryKey, (list) =>
      list?.some((c) => c.id === category.id) ? list.map((c) => (c.id === category.id ? category : c)) : [...(list ?? []), category],
    );
    // A category's bucket (or archiving it) moves the money plan's split (ADR 0036). Returned: the mutation stays pending until it lands.
    return queryClient.invalidateQueries({ queryKey: ["plan"] });
  };

  // The form awaits create and edit and shows their errors itself.
  const create = useMutation({ mutationFn: (input: CreateCategoryInput) => createCategory(input), onSuccess: put, meta: { inline: true, action: "save the category" } });
  const update = useMutation({
    mutationFn: ({ id, input, base }: { id: string; input: UpdateCategoryInput; base?: number }) => updateCategory(id, input, base),
    onSuccess: put,
    meta: { inline: true, action: "save the category" },
  });
  const toggle = useMutation({
    mutationFn: ({ id, archived }: { id: string; archived: boolean }) => updateCategory(id, { archived }),
    onSuccess: put,
    onError: (error, { archived }) => toast.error(describeError(error, archived ? "archive the category" : "restore the category")),
  });

  return {
    create,
    update,
    archive: (category: Category) =>
      toggle.mutate(
        { id: category.id, archived: true },
        { onSuccess: () => toast(`Archived ${category.name}`, { action: { label: "Undo", onClick: () => toggle.mutate({ id: category.id, archived: false }) } }) },
      ),
    restore: (category: Category) => toggle.mutate({ id: category.id, archived: false }),
  };
}
