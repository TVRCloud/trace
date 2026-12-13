import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Transaction } from "@trace/shared/transactions";
import { toast } from "sonner";
import { describeError } from "@/lib/api-error";
import { refreshMoney } from "@/lib/transactions";
import { confirmReview } from "../api/confirm-review";

/**
 * "Confirm" on a captured payment's detail. Optimistic (states.md, low-risk and reversible): the detail reads
 * Confirmed at once and goes back with a toast if the request fails. Review, its badge and the lists refresh after.
 */
export function useConfirmReview() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (t: Transaction) => confirmReview(t.id),
    onMutate: async (t) => {
      await queryClient.cancelQueries({ queryKey: ["transaction", t.id] });
      queryClient.setQueryData<Transaction>(["transaction", t.id], (row) => (row ? { ...row, reviewStatus: "confirmed" } : row));
    },
    onSuccess: () => toast("Confirmed"),
    onError: (e, t) => {
      queryClient.setQueryData<Transaction>(["transaction", t.id], (row) => (row ? { ...row, reviewStatus: t.reviewStatus } : row));
      toast.error(describeError(e, "confirm the payment"));
    },
    onSettled: () => {
      void queryClient.invalidateQueries({ queryKey: ["review"] });
      refreshMoney(queryClient);
    },
  });
}
