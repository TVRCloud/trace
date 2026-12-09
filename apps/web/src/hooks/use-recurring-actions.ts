import { useMutation, useQueryClient } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import type { CreateRecurringInput, RecurringSeries, UpdateRecurringInput } from "@trace/shared/recurring";
import { toast } from "sonner";
import { createRecurring, deleteRecurring, postRecurring, recurringQuery, skipRecurring, updateRecurring } from "@/lib/recurring";
import { MONEY_KEYS } from "@/lib/transactions";
import { shortDay } from "@/lib/recurring-view";

/** Add, change, delete, post and skip recurring series, then refresh what each one moves. */
export function useRecurringActions() {
  const queryClient = useQueryClient();
  const refreshList = () => void queryClient.invalidateQueries({ queryKey: recurringQuery.queryKey });
  const refreshMoney = () => {
    for (const key of MONEY_KEYS) void queryClient.invalidateQueries({ queryKey: [...key] });
  };
  const create = useMutation({ mutationFn: (input: CreateRecurringInput) => createRecurring(input), onSuccess: refreshList });
  const update = useMutation({ mutationFn: ({ id, input }: { id: string; input: UpdateRecurringInput }) => updateRecurring(id, input), onSuccess: refreshList });
  const remove = useMutation({
    mutationFn: (s: RecurringSeries) => deleteRecurring(s.id),
    onSuccess: () => {
      refreshList();
      toast("Deleted");
    },
    onError: (e) => toast.error(e.message),
  });
  const post = useMutation({
    mutationFn: (s: RecurringSeries) => postRecurring(s.id),
    onSuccess: ({ transaction }) => {
      refreshList();
      refreshMoney();
      // null: that occurrence was already added (a second tap, or the cron got there first).
      toast(transaction ? `Added ${formatMoney(transaction.amount)}` : "Already added");
    },
    onError: (e) => {
      refreshList();
      toast.error(e.message);
    },
  });
  const skip = useMutation({
    mutationFn: (s: RecurringSeries) => skipRecurring(s.id),
    onSuccess: (_series, s) => {
      refreshList();
      toast(s.nextDue ? `Skipped ${shortDay(s.nextDue, localDate())}` : "Skipped");
    },
    onError: (e) => toast.error(e.message),
  });
  return { create, update, remove, post, skip };
}
