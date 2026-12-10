import { newId } from "@trace/shared/id";
import type { RecurringSeries } from "@trace/shared/recurring";
import { useRef, useState } from "react";
import { toast } from "sonner";
import { useRecurringActions } from "@/hooks/use-recurring-actions";
import { ApiError, conflictCurrent } from "@/lib/api-error";
import { QUEUED_MESSAGE, enqueue, removeEntry } from "@/lib/outbox";
import type { OutboxKind } from "@/lib/outbox-queue";
import { type RecurringFormErrors, type RecurringFormValues, recurringErrors, toCreateRecurring, toUpdateRecurring } from "../utils/recurring-form";

type Last = { kind: OutboxKind; entityId: string; input: unknown; base?: number };

/**
 * Saving one series (issue #56): the create id stays for the form's life, an
 * edit sends the updatedAt it started from (409 when it changed elsewhere), and
 * a save that can't reach Trace can wait in the pending list. `save` returns
 * field errors, or null when it saved or failed as a whole (`error`).
 */
export function useRecurringSave({ series, outboxKey, createId, onSaved }: { series?: RecurringSeries; outboxKey?: string; createId?: string; onSaved: () => void }) {
  const { create, update } = useRecurringActions();
  const id = useRef(createId ?? newId());
  const last = useRef<Last | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [base, setBase] = useState<number | undefined>(series?.updatedAt);

  async function save(values: RecurringFormValues, baseOverride?: number): Promise<RecurringFormErrors | null> {
    setError(null);
    try {
      if (series) {
        const parsed = toUpdateRecurring(values, series);
        if (!parsed.ok) return parsed.errors;
        const editBase = baseOverride ?? base;
        if (parsed.input) {
          // A queued edit keeps its base, so a newer change elsewhere is a conflict when it is sent.
          last.current = { kind: "recurring.update", entityId: series.id, input: parsed.input, base: editBase };
          await update.mutateAsync({ id: series.id, input: parsed.input, base: editBase });
        }
      } else {
        const parsed = toCreateRecurring(values, id.current);
        if (!parsed.ok) return parsed.errors;
        last.current = { kind: "recurring.create", entityId: id.current, input: parsed.input };
        await create.mutateAsync(parsed.input);
        id.current = newId();
      }
      if (outboxKey) removeEntry(outboxKey);
      onSaved();
      return null;
    } catch (err) {
      if (err instanceof ApiError && err.issues.length) return recurringErrors(err.issues);
      setError(err);
      return null;
    }
  }

  function queue(label: string, draft: RecurringFormValues) {
    if (!last.current) return;
    enqueue({ ...last.current, label, draft });
    if (last.current.kind === "recurring.create") id.current = newId();
    toast(QUEUED_MESSAGE);
    setError(null);
    onSaved();
  }

  return {
    save,
    queue,
    error,
    clearError: () => setError(null),
    latest: conflictCurrent<RecurringSeries>(error),
    rebase: (updatedAt: number) => setBase(updatedAt),
    pending: create.isPending || update.isPending,
    saved: update.isSuccess,
  };
}
