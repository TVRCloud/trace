import { useMutation, useQueryClient } from "@tanstack/react-query";
import { formatMoney } from "@trace/shared/money";
import type { CreateRecurringInput, RecurringSeries, UpdateRecurringInput } from "@trace/shared/recurring";
import { toast } from "sonner";
import { useToday } from "@/hooks/use-today";
import { describeError, isConflict } from "@/lib/api-error";
import { createRecurring, deleteRecurring, postRecurring, recurringQuery, skipRecurring, updateRecurring } from "@/lib/recurring";
import { refreshMoney } from "@/lib/transactions";
import { shortDay } from "@/lib/recurring-view";

/** Add, change, delete, post and skip recurring series, then refresh what each one moves. */
export function useRecurringActions() {
  const today = useToday();
  const queryClient = useQueryClient();
  // Home's "bills due" comes with the overview, so it follows every change here.
  // The plan lists upcoming bills, so it follows too. Returned from onSuccess: buttons stay pending until the lists are fresh.
  const refreshList = () => Promise.all([recurringQuery.queryKey, ["overview"], ["plan"]].map((queryKey) => queryClient.invalidateQueries({ queryKey })));
  // Create and update are awaited by the form, which shows their errors itself.
  const create = useMutation({
    mutationFn: (input: CreateRecurringInput) => createRecurring(input),
    onSuccess: refreshList,
    meta: { inline: true, action: "save the recurring payment" },
  });
  const update = useMutation({
    mutationFn: ({ id, input, base }: { id: string; input: UpdateRecurringInput; base?: number }) => updateRecurring(id, input, base),
    onSuccess: refreshList,
    meta: { inline: true, action: "save the recurring payment" },
  });
  const remove = useMutation({
    mutationFn: (s: RecurringSeries) => deleteRecurring(s.id),
    onSuccess: () => {
      toast("Deleted");
      return refreshList();
    },
    onError: (e) => toast.error(describeError(e, "delete the recurring payment")),
  });
  const post = useMutation({
    mutationFn: (s: RecurringSeries) => postRecurring(s.id, s.nextDue),
    onSuccess: ({ transaction, series }) => {
      // The answer's series is the truth: show it at once, then refetch.
      queryClient.setQueryData<RecurringSeries[]>(recurringQuery.queryKey, (list) => list?.map((r) => (r.id === series.id ? series : r)));
      // null: that occurrence was already added (a second tap, or the cron got there first).
      toast(transaction ? `Added ${formatMoney(transaction.amount)}` : "Already added");
      return Promise.all([refreshList(), refreshMoney(queryClient)]);
    },
    onError: (e) => {
      toast.error(describeError(e, "add the payment"));
      return refreshList();
    },
  });
  const skip = useMutation({
    mutationFn: (s: RecurringSeries) => skipRecurring(s.id, s.nextDue),
    onSuccess: (series, s) => {
      queryClient.setQueryData<RecurringSeries[]>(recurringQuery.queryKey, (list) => list?.map((r) => (r.id === series.id ? series : r)));
      toast(s.nextDue ? `Skipped ${shortDay(s.nextDue, today)}` : "Skipped");
      return refreshList();
    },
    onError: (e) => {
      // 409: the occurrence was already posted (or moved on another device), not skipped. Refresh to show where it stands, with no "Skipped" toast.
      if (isConflict(e)) {
        toast.message("This one already moved on. Showing the latest.");
        return Promise.all([refreshList(), refreshMoney(queryClient)]);
      }
      toast.error(describeError(e, "skip this payment"));
    },
  });
  return { create, update, remove, post, skip };
}
