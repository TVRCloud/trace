import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Budget, CreateBudgetInput, UpdateBudgetInput } from "@trace/shared/budgets";
import { toast } from "sonner";
import { describeError } from "@/lib/api-error";
import { createBudget, deleteBudget, updateBudget } from "../api/budgets-api";

/**
 * Add, change and delete budgets; delete offers Undo (the same create brings it back).
 * Create and update are awaited by the budget form, which shows their errors
 * itself (meta.inline: no toast on top).
 */
export function useBudgetActions() {
  const queryClient = useQueryClient();
  // Returned from onSuccess: the mutation stays pending until the lists are fresh.
  const refresh = () => Promise.all(["budgets", "overview", "plan"].map((k) => queryClient.invalidateQueries({ queryKey: [k] })));
  const create = useMutation({ mutationFn: (input: CreateBudgetInput) => createBudget(input), onSuccess: refresh, meta: { inline: true } });
  const update = useMutation({
    mutationFn: ({ id, input, base }: { id: string; input: UpdateBudgetInput; base?: number }) => updateBudget(id, input, base),
    onSuccess: refresh,
    meta: { inline: true },
  });
  const restore = useMutation({ mutationFn: (input: CreateBudgetInput) => createBudget(input), onSuccess: refresh, meta: { action: "bring the budget back" } });
  const remove = useMutation({
    mutationFn: (b: Budget) => deleteBudget(b.id),
    onSuccess: (_d, b) => {
      toast("Budget deleted", {
        action: {
          label: "Undo",
          onClick: () =>
            restore.mutate({ id: b.id, categoryId: b.categoryId, month: b.month, amount: b.amount, alertPercent: b.alertPercent, rollover: b.rollover, active: b.active }),
        },
      });
      return refresh();
    },
    onError: (e) => toast.error(describeError(e, "delete the budget")),
  });
  return { create, update, remove };
}
