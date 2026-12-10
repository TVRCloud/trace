import type { RecurringSeries } from "@trace/shared/recurring";
import { Pause, Play, Trash2 } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { useCanWrite } from "@/hooks/use-can-write";
import { useRecurringActions } from "@/hooks/use-recurring-actions";
import { describeError } from "@/lib/api-error";

/** Pause or resume, and delete (asked first), under an open series. A failed pause says so; deletes wait for a connection. */
export function RecurringManage({ series, onDone }: { series: RecurringSeries; onDone: () => void }) {
  const { update, remove } = useRecurringActions();
  const [confirmDelete, setConfirmDelete] = useState(false);
  const { canWrite, reason } = useCanWrite("delete it");
  const verb = series.paused ? "resume" : "pause";
  return (
    <div className="flex flex-col gap-2 border-t border-line2 pt-4 sm:flex-row">
      {series.nextDue !== null ? (
        <Button
          type="button"
          variant="secondary"
          disabled={update.isPending}
          onClick={() =>
            update.mutate(
              { id: series.id, input: { paused: !series.paused } },
              { onSuccess: onDone, onError: (e) => toast.error(describeError(e, `${verb} this bill`)) },
            )
          }
        >
          {series.paused ? <Play /> : <Pause />} {series.paused ? "Resume" : "Pause"}
        </Button>
      ) : null}
      {confirmDelete ? (
        <div className="flex flex-1 items-center gap-2" role="group" aria-label="Confirm delete">
          <span className="flex-1 text-body-sm">Delete this? Past entries stay.</span>
          <Button type="button" variant="ghost" onClick={() => setConfirmDelete(false)}>
            Keep
          </Button>
          <Button type="button" variant="ghost" className="text-expense" disabled={remove.isPending || !canWrite} title={reason} onClick={() => remove.mutate(series, { onSuccess: onDone })}>
            <Trash2 /> Delete
          </Button>
        </div>
      ) : (
        <Button type="button" variant="ghost" className="text-expense" onClick={() => setConfirmDelete(true)}>
          <Trash2 /> Delete
        </Button>
      )}
    </div>
  );
}
