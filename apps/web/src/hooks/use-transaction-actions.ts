import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { CreateTransactionInput, Transaction, UpdateTransactionInput } from "@trace/shared/transactions";
import { toast } from "sonner";
import { describeError } from "@/lib/api-error";
import { isReachable } from "@/lib/connection";
import { createTransaction, deleteTransaction, refreshMoney, restoreTransaction, updateTransaction } from "@/lib/transactions";

/**
 * Add, change and delete transactions, then refresh what money touches (lists
 * from their first page, balances, Overview, budgets). Delete offers Undo.
 * Create and update are awaited by the form, which shows their errors itself.
 */
export function useTransactionActions() {
  const queryClient = useQueryClient();
  const refresh = () => refreshMoney(queryClient);
  const create = useMutation({
    mutationFn: (input: CreateTransactionInput) => createTransaction(input),
    onSuccess: refresh,
    meta: { inline: true, action: "save the transaction" },
  });
  const update = useMutation({
    mutationFn: ({ id, input, base }: { id: string; input: UpdateTransactionInput; base?: number }) => updateTransaction(id, input, base),
    // The detail goes back to its receipt view after a save: show the saved row there at once, not the old one.
    onSuccess: (saved) => {
      queryClient.setQueryData(["transaction", saved.id], saved);
      return refresh();
    },
    meta: { inline: true, action: "save the transaction" },
  });
  const restore = useMutation({
    mutationFn: (id: string) => restoreTransaction(id),
    onSuccess: refresh,
    onError: (e) => toast.error(describeError(e, "bring the transaction back")),
  });
  const remove = useMutation({
    mutationFn: (t: Transaction) => deleteTransaction(t.id),
    onSuccess: (_data, t) => {
      toast("Deleted", { action: {
          label: "Undo",
          // Undo is never queued: offline, say why it waits instead of failing with a network error.
          onClick: () => (isReachable() ? restore.mutate(t.id) : toast.error("Connect to the internet to undo it.")),
        },
      });
      return refresh();
    },
    onError: (e) => toast.error(describeError(e, "delete the transaction")),
  });
  return { create, update, remove };
}
