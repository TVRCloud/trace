import { useQuery, useQueryClient } from "@tanstack/react-query";
import type { TransactionFormValues } from "@trace/shared/transaction-form";
import { NotFound } from "@/components/feedback/not-found";
import { PageError } from "@/components/feedback/page-error";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { Button } from "@/components/ui/button";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { cachedTransaction, transactionQuery } from "@/lib/transactions";
import { TransactionForm } from "./transaction-form";

/**
 * The open transaction (?open=) or a queued save being fixed. The row from the
 * loaded list shows at once and refreshes in the background; a 404 says it was
 * deleted with a way back, any other failure offers Retry.
 */
export function TransactionDetail({
  openId,
  fix,
  onClose,
  onDirtyChange,
}: {
  openId?: string;
  fix: OutboxEntry | null;
  onClose: () => void;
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

  if (fix?.kind === "transaction.create") {
    return <TransactionForm key={fix.key} initialValues={fix.draft as TransactionFormValues} outboxKey={fix.key} createId={fix.entityId ?? undefined} onDone={onClose} onDirtyChange={onDirtyChange} />;
  }
  if (single.data) {
    const fixing = fix?.kind === "transaction.update" ? fix : null;
    return (
      <TransactionForm
        key={`${single.data.id}${fixing ? `:${fixing.key}` : ""}`}
        transaction={single.data}
        initialValues={fixing ? (fixing.draft as TransactionFormValues) : undefined}
        outboxKey={fixing?.key}
        onDone={onClose}
        onDirtyChange={onDirtyChange}
      />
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
  return showSkeleton ? <SkeletonCard label="Loading the transaction" lines={6} /> : null;
}
