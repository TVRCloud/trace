import { newId } from "@trace/shared/id";
import { type TransactionFormErrors, type TransactionFormValues, toCreateTransaction, toUpdateTransaction, transactionErrors } from "@trace/shared/transaction-form";
import type { Transaction } from "@trace/shared/transactions";
import { useRef, useState } from "react";
import { toast } from "sonner";
import { useToday } from "@/hooks/use-today";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { ApiError, conflictCurrent } from "@/lib/api-error";
import { QUEUED_MESSAGE, enqueue, removeEntry } from "@/lib/outbox";
import type { OutboxKind } from "@/lib/outbox-queue";

type Last = { kind: OutboxKind; entityId: string; input: unknown; base?: number };

/**
 * Saving one transaction (issue #56). The create id stays the same for the
 * form's life, so a retry or a queued save never adds it twice. An edit sends
 * the updatedAt it started from; a 409 means it changed on another device.
 * `save` returns field errors to show, or null when it saved or failed as a
 * whole (`error`, shown by SaveProblem).
 */
export function useTransactionSave({ transaction, outboxKey, createId, onSaved }: { transaction?: Transaction; outboxKey?: string; createId?: string; onSaved: () => void }) {
  const { create, update, remove } = useTransactionActions();
  // Today in the settings time zone: an entry dated today stores the real moment now.
  const today = useToday();
  // A failed queued create being fixed keeps its id, so the fix replaces it in the list.
  const id = useRef(createId ?? newId());
  const last = useRef<Last | null>(null);
  const [error, setError] = useState<unknown>(null);
  // The version the edit is based on; "Use the latest" and "Keep mine" move it to the current row's.
  const [base, setBase] = useState<number | undefined>(transaction?.updatedAt);

  const done = () => {
    if (outboxKey) removeEntry(outboxKey);
    onSaved();
  };

  async function save(values: TransactionFormValues, baseOverride?: number): Promise<TransactionFormErrors | null> {
    setError(null);
    try {
      if (transaction) {
        const parsed = toUpdateTransaction(values, transaction, today);
        if (!parsed.ok) return parsed.errors;
        const editBase = baseOverride ?? base;
        if (parsed.input) {
          // A queued edit keeps its base, so a newer change elsewhere is a conflict when it is sent.
          last.current = { kind: "transaction.update", entityId: transaction.id, input: parsed.input, base: editBase };
          await update.mutateAsync({ id: transaction.id, input: parsed.input, base: editBase });
        }
      } else {
        const parsed = toCreateTransaction(values, id.current, today);
        if (!parsed.ok) return parsed.errors;
        last.current = { kind: "transaction.create", entityId: id.current, input: parsed.input };
        await create.mutateAsync(parsed.input);
        id.current = newId();
      }
      done();
      return null;
    } catch (err) {
      if (err instanceof ApiError && err.issues.length) return transactionErrors(err.issues);
      setError(err);
      return null;
    }
  }

  /** "Save when connection is back": the same request waits in the pending list. */
  function queue(label: string, draft: TransactionFormValues) {
    if (!last.current) return;
    enqueue({ ...last.current, label, draft });
    if (last.current.kind === "transaction.create") id.current = newId();
    toast(QUEUED_MESSAGE);
    setError(null);
    onSaved();
  }

  return {
    save,
    queue,
    error,
    clearError: () => setError(null),
    /** The row as it is now, when the save hit a conflict. */
    latest: conflictCurrent<Transaction>(error),
    rebase: (updatedAt: number) => setBase(updatedAt),
    pending: create.isPending || update.isPending,
    remove,
    saved: update.isSuccess,
  };
}
