import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Budget, CreateBudgetInput, UpdateBudgetInput } from "@trace/shared/budgets";
import { Haptics } from "@/lib/haptics";
import { snackbar } from "@/lib/snackbar";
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
      Haptics.warn();
      snackbar.show("Budget deleted", {
        label: "Undo",
        onPress: () => create.mutate({ id: b.id, categoryId: b.categoryId, month: b.month, amount: b.amount, alertPercent: b.alertPercent, rollover: b.rollover, active: b.active }),
      });
    },
    onError: (e) => snackbar.show(e.message),
  });
  return { create, update, remove };
}
