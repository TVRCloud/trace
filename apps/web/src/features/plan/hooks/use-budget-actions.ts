import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Budget, CreateBudgetInput, UpdateBudgetInput } from "@trace/shared/budgets";
import { toast } from "sonner";
import { createBudget, deleteBudget, updateBudget } from "../api/budgets-api";

/** Add, change and delete budgets; delete offers Undo (the same create brings it back). */
export function useBudgetActions() {
  const queryClient = useQueryClient();
  const refresh = () => {
    void queryClient.invalidateQueries({ queryKey: ["budgets"] });
    void queryClient.invalidateQueries({ queryKey: ["overview"] });
  };
  const create = useMutation({ mutationFn: (input: CreateBudgetInput) => createBudget(input), onSuccess: refresh });
  const update = useMutation({ mutationFn: ({ id, input }: { id: string; input: UpdateBudgetInput }) => updateBudget(id, input), onSuccess: refresh });
  const remove = useMutation({
    mutationFn: (b: Budget) => deleteBudget(b.id),
    onSuccess: (_d, b) => {
      refresh();
      toast("Budget deleted", {
        action: {
          label: "Undo",
          onClick: () =>
            create.mutate({ id: b.id, categoryId: b.categoryId, month: b.month, amount: b.amount, alertPercent: b.alertPercent, rollover: b.rollover, active: b.active }),
        },
      });
    },
    onError: (e) => toast.error(e.message),
  });
  return { create, update, remove };
}
