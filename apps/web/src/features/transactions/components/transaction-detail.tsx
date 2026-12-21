import { useQuery, useQueryClient } from "@tanstack/react-query";
import type { TransactionFormValues } from "@trace/shared/transaction-form";
import { ArrowLeft } from "lucide-react";
import { useEffect, useRef } from "react";
import { NotFound } from "@/components/feedback/not-found";
import { PageError } from "@/components/feedback/page-error";
import { Reserved } from "@/components/feedback/reserved";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { cachedTransaction, transactionQuery } from "@/lib/transactions";
import { ReceiptSkeleton } from "./receipt-skeleton";
import { TransactionForm } from "./transaction-form";
import { TransactionReceipt } from "./transaction-receipt";

/**
 * The open transaction (?open=) or a queued save being fixed. It opens as a receipt; Edit turns it into the form in
 * place, and saving or "Back to details" returns to the receipt. The row from the loaded list shows at once and
 * refreshes in the background; a 404 says it was deleted with a way back, any other failure offers Retry.
 * Focus follows the switch: into the amount when editing starts, back to the ••• button when it ends.
 */
export function TransactionDetail({
  openId,
  fix,
  editing,
  sending,
  onEdit,
  onBack,
  onSaved,
  onClose,
  onDeleted,
  onDirtyChange,
}: {
  openId?: string;
  fix: OutboxEntry | null;
  editing: boolean;
  sending: boolean;
  onEdit: () => void;
  /** Leave the form for the receipt (asks first when there are unsaved edits). */
  onBack: () => void;
  /** The form saved: back to the receipt. */
  onSaved: () => void;
  onClose: () => void;
  /** Delete went through: the detail closes and focus goes to the list. */
  onDeleted: () => void;
  onDirtyChange: (dirty: boolean) => void;
}) {
  const queryClient = useQueryClient();
  const id = fix?.kind === "transaction.update" ? (fix.entityId ?? "") : (openId ?? "");
  const single = useQuery({
    ...transactionQuery(id),
    enabled: !!id && fix?.kind !== "transaction.create",
    initialData: () => cachedTransaction(queryClient, id),
    // Shown at once from the list, then checked again (it may have changed elsewhere).
    initialDataUpdatedAt: 0,
  });
  const showSkeleton = useDelayedLoading(single.isPending && !!id);
  const root = useRef<HTMLDivElement>(null);
  const editingBefore = useRef(editing);
  useEffect(() => {
    if (editingBefore.current === editing) return;
    editingBefore.current = editing;
    const target = editing ? root.current?.querySelector<HTMLElement>("#tx-amount") : root.current?.querySelector<HTMLElement>("[data-receipt-edit]");
    target?.focus();
  }, [editing]);

  if (fix?.kind === "transaction.create") {
    return <TransactionForm key={fix.key} initialValues={fix.draft as TransactionFormValues} outboxKey={fix.key} createId={fix.entityId ?? undefined} onDone={onClose} onDirtyChange={onDirtyChange} />;
  }
  if (single.data) {
    const fixing = fix?.kind === "transaction.update" ? fix : null;
    // Editing starts from the server's row, not the list's copy: the form sends its updatedAt as the base, so a stale copy would 409.
    // If that check failed, edit the list copy: a stale base is a 409 the form already handles.
    if (editing && !fixing && single.dataUpdatedAt === 0 && !single.isError) {
      return (
        <Reserved visible={showSkeleton}>
          <ReceiptSkeleton />
        </Reserved>
      );
    }
    if (!editing && !fixing) {
      return (
        <div ref={root}>
          <TransactionReceipt transaction={single.data} sending={sending} onEdit={onEdit} onDeleted={onDeleted} />
        </div>
      );
    }
    return (
      <div ref={root} className="flex flex-col gap-3">
        {fixing ? null : (
          <Button type="button" variant="ghost" size="sm" className="-ml-3 self-start" onClick={onBack}>
            <ArrowLeft /> Back to details
          </Button>
        )}
        <TransactionForm
          key={`${single.data.id}${fixing ? `:${fixing.key}` : ""}`}
          transaction={single.data}
          initialValues={fixing ? (fixing.draft as TransactionFormValues) : undefined}
          outboxKey={fixing?.key}
          onDone={fixing ? onClose : onSaved}
          onDeleted={onDeleted}
          onDirtyChange={onDirtyChange}
        />
      </div>
    );
  }
  if (single.isError) {
    if ((single.error as { status?: number }).status === 404) {
      return (
        <NotFound
          title="This transaction was deleted"
          body="It may have been deleted on another device."
          action={
            <Button size="lg" variant="secondary" onClick={onClose}>
              Back to the list
            </Button>
          }
        />
      );
    }
    return <PageError error={single.error} what="load this transaction" onRetry={() => void single.refetch()} retrying={single.isRefetching} />;
  }
  return (
    <Reserved visible={showSkeleton}>
      <ReceiptSkeleton />
    </Reserved>
  );
}
