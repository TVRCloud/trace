import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Transaction } from "@trace/shared/transactions";
import { toast } from "sonner";
import { describeError } from "@/lib/api-error";
import { isReachable } from "@/lib/connection";
import { refreshMoney } from "@/lib/transactions";
import { confirmReview, unconfirmReview } from "../api/confirm-review";

/**
 * "Confirm" on a captured payment's detail. Optimistic (states.md, low-risk and reversible): the detail reads
 * Confirmed at once and goes back with a toast if the request fails. Review, its badge and the lists refresh after.
 */
export function useConfirmReview() {
  const queryClient = useQueryClient();
  const unconfirm = useMutation({
    mutationFn: (id: string) => unconfirmReview(id),
    onSuccess: (_data, id) => {
      queryClient.setQueryData<Transaction>(["transaction", id], (row) => (row ? { ...row, reviewStatus: "unreviewed" } : row));
      return refreshMoney(queryClient);
    },
    onError: (e) => toast.error(describeError(e, "undo the confirm")),
  });
  return useMutation({
    mutationFn: (t: Transaction) => confirmReview(t.id),
    onMutate: async (t) => {
      await queryClient.cancelQueries({ queryKey: ["transaction", t.id] });
      queryClient.setQueryData<Transaction>(["transaction", t.id], (row) => (row ? { ...row, reviewStatus: "confirmed" } : row));
    },
    onSuccess: (_data, t) =>
      toast("Confirmed", {
        action: {
          label: "Undo",
          // Undo is never queued: offline, say why it waits instead of failing with a network error.
          onClick: () => (isReachable() ? unconfirm.mutate(t.id) : toast.error("Connect to the internet to undo it.")),
        },
      }),
    onError: (e, t) => {
      queryClient.setQueryData<Transaction>(["transaction", t.id], (row) => (row ? { ...row, reviewStatus: t.reviewStatus } : row));
      toast.error(describeError(e, "confirm the payment"));
    },
    onSettled: () => refreshMoney(queryClient),
  });
}
