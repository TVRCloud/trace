import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { CreateTransactionInput, Transaction, UpdateTransactionInput } from "@trace/shared/transactions";
import { toast } from "sonner";
import { MONEY_KEYS, createTransaction, deleteTransaction, restoreTransaction, updateTransaction } from "@/lib/transactions";

/**
 * Add, change and delete transactions, then refresh everything money touches
 * (lists, balances, Overview, budgets). Delete offers Undo.
 */
export function useTransactionActions() {
  const queryClient = useQueryClient();
  const refresh = () => {
    for (const key of MONEY_KEYS) void queryClient.invalidateQueries({ queryKey: [...key] });
  };
  const create = useMutation({ mutationFn: (input: CreateTransactionInput) => createTransaction(input), onSuccess: refresh });
  const update = useMutation({ mutationFn: ({ id, input }: { id: string; input: UpdateTransactionInput }) => updateTransaction(id, input), onSuccess: refresh });
  const restore = useMutation({ mutationFn: (id: string) => restoreTransaction(id), onSuccess: refresh, onError: (e) => toast.error(e.message) });
  const remove = useMutation({
    mutationFn: (t: Transaction) => deleteTransaction(t.id),
    onSuccess: (_data, t) => {
      refresh();
      toast("Deleted", { action: { label: "Undo", onClick: () => restore.mutate(t.id) } });
    },
    onError: (e) => toast.error(e.message),
  });
  return { create, update, remove };
}
