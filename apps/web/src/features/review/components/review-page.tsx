import { useQuery } from "@tanstack/react-query";
import { REASON_TEXT } from "@trace/shared/captures";
import { formatMoney } from "@trace/shared/money";
import { dayLabel } from "@trace/shared/transactions";
import { Check, CheckCheck, Inbox, MessageSquareText } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { MasterDetail } from "@/components/layout/master-detail";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useCanWrite } from "@/hooks/use-can-write";
import { useToday } from "@/hooks/use-today";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { useWide } from "@/hooks/use-wide";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { reviewQuery } from "../api/review-api";
import { useReviewActions } from "../hooks/use-review-actions";
import { CaptureRow } from "./capture-row";
import { ConfirmAllDialog } from "./confirm-all-dialog";
import { NeedsReviewRow } from "./needs-review-row";
import { ReviewListRow } from "./review-list-row";

/**
 * Review (old reconcile): "Needs review" holds payments read from your bank
 * messages, to confirm, re-file, or remove as "Not mine" or a duplicate;
 * "Couldn't match" holds messages to turn into a payment or discard. On a wide
 * window the list is compact and the opened item shows in a side panel beside
 * it (like Transactions); on a narrower one each item is a full card in the list.
 */
export function ReviewPage() {
  const query = useQuery(reviewQuery);
  const [tab, setTab] = useState<"needs" | "match">("needs");
  const [asking, setAsking] = useState(false);
  const actions = useReviewActions();
  const { canWrite, reason } = useCanWrite("confirm every payment");
  const needs = query.data?.needsReview ?? [];
  const match = query.data?.couldntMatch ?? [];
  const categories = useQuery(categoriesQuery).data ?? [];
  const wide = useWide();
  const today = useToday();
  const accounts = new Map((useQuery(accountsQuery).data ?? []).map((a) => [a.id, a]));
  const [selectedId, setSelectedId] = useState<string | null>(null);
  // The opened item leaves the list once it is confirmed or discarded; the panel then shows its hint again.
  const selectedNeed = wide && tab === "needs" ? needs.find((t) => t.id === selectedId) : undefined;
  const selectedMatch = wide && tab === "match" ? match.find((c) => c.id === selectedId) : undefined;
  // Nothing in the cards holds unsaved work worth a question: the actions are one tap each.
  const gate = useUnsavedGate(false);

  const needsList = needs.length ? (
    <ul className="flex flex-col gap-3">
      {needs.map((t) =>
        wide ? (
          <ReviewListRow
            key={t.id}
            title={t.payee || categories.find((c) => c.id === t.categoryId)?.name || "Payment"}
            detail={`${t.type === "income" ? "Received" : "Paid"} · ${accounts.get(t.accountId)?.name ?? "Account"} · ${dayLabel(t.localDate, today)}`}
            amount={`${t.type === "income" ? "+" : "−"}${formatMoney(t.amount)}`}
            selected={t.id === selectedId}
            onSelect={() => setSelectedId(t.id)}
          />
        ) : (
          <NeedsReviewRow key={t.id} item={t} categories={categories} />
        ),
      )}
    </ul>
  ) : (
    <EmptyState icon={Check} title="All caught up" body="Payments read from your bank messages show here until you confirm them." />
  );

  const matchList = match.length ? (
    <ul className="flex flex-col gap-3">
      {match.map((c) =>
        wide ? (
          <ReviewListRow
            key={c.id}
            title={c.merchant || c.bankName || c.sender || "Bank message"}
            detail={c.reason ? REASON_TEXT[c.reason] : "Waiting"}
            amount={c.amount !== null && c.type !== null ? `${c.type === "income" ? "+" : "−"}${formatMoney(c.amount, { currency: c.currency ?? undefined })}` : "No amount"}
            selected={c.id === selectedId}
            onSelect={() => setSelectedId(c.id)}
          />
        ) : (
          <CaptureRow key={c.id} capture={c} categories={categories} />
        ),
      )}
    </ul>
  ) : (
    <EmptyState icon={MessageSquareText} title="Nothing waiting" body="Messages we couldn't match to an account or read for sure wait here for you." />
  );

  const body = (
    <div className="flex max-w-3xl flex-col gap-4 xl:max-w-none">
      {reason && tab === "needs" && needs.length > 1 ? <p className="text-footnote text-ink2">{reason}</p> : null}
      <Tabs value={tab} onValueChange={(v) => setTab(v as "needs" | "match")}>
        <TabsList>
          <TabsTrigger value="needs">Needs review{needs.length ? ` (${needs.length})` : ""}</TabsTrigger>
          <TabsTrigger value="match">Couldn't match{match.length ? ` (${match.length})` : ""}</TabsTrigger>
        </TabsList>
      </Tabs>
      <QueryState
        query={query}
        what="load Review"
        skeleton={
          <div className="flex flex-col gap-3">
            <SkeletonCard label="Loading Review" lines={2} />
            <SkeletonCard lines={2} />
          </div>
        }
      >
        {() => (tab === "needs" ? needsList : matchList)}
      </QueryState>
    </div>
  );

  return (
    <>
      <PageHeader
        title="Review"
        subtitle="Payments read from your bank messages."
        actions={
          tab === "needs" && needs.length > 1 ? (
            <Button variant="secondary" onClick={() => setAsking(true)} disabled={actions.confirmAll.isPending || !canWrite} title={reason}>
              <CheckCheck /> Confirm all
            </Button>
          ) : null
        }
      />
      {wide ? (
        <MasterDetail
          title={selectedMatch ? "Message to sort out" : "Payment to confirm"}
          description={selectedMatch ? "Turn it into a payment, or discard it." : "Confirm it, re-file it, or remove it."}
          detailKey={selectedId ?? undefined}
          detail={
            selectedNeed ? (
              <NeedsReviewRow key={selectedNeed.id} item={selectedNeed} categories={categories} bare />
            ) : selectedMatch ? (
              <CaptureRow key={selectedMatch.id} capture={selectedMatch} categories={categories} bare />
            ) : null
          }
          onClose={() => setSelectedId(null)}
          gate={gate}
          emptyIcon={Inbox}
          emptyTitle="Pick a payment"
          emptyBody="Open one from the list to check it, re-file it or remove it."
        >
          {body}
        </MasterDetail>
      ) : (
        body
      )}
      <ConfirmAllDialog
        open={asking}
        count={needs.length}
        pending={actions.confirmAll.isPending}
        onOpenChange={setAsking}
        onConfirm={() => actions.confirmAll.mutate(undefined, { onSettled: () => setAsking(false) })}
      />
    </>
  );
}
