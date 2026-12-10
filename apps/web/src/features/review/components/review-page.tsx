import { useQuery } from "@tanstack/react-query";
import { Check, CheckCheck, MessageSquareText } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useCanWrite } from "@/hooks/use-can-write";
import { categoriesQuery } from "@/lib/categories";
import { reviewQuery } from "../api/review-api";
import { useReviewActions } from "../hooks/use-review-actions";
import { CaptureRow } from "./capture-row";
import { ConfirmAllDialog } from "./confirm-all-dialog";
import { NeedsReviewRow } from "./needs-review-row";

/**
 * Review (old reconcile): "Needs review" holds payments read from your bank
 * messages, to confirm, re-file, or remove as "Not mine" or a duplicate;
 * "Couldn't match" holds messages to turn into a payment or discard.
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
      <div className="flex max-w-3xl flex-col gap-4">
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
          {() =>
            tab === "needs" ? (
              needs.length ? (
                <ul className="flex flex-col gap-3">
                  {needs.map((t) => (
                    <NeedsReviewRow key={t.id} item={t} categories={categories} />
                  ))}
                </ul>
              ) : (
                <EmptyState icon={Check} title="All caught up" body="Payments read from your bank messages show here until you confirm them." />
              )
            ) : match.length ? (
              <ul className="flex flex-col gap-3">
                {match.map((c) => (
                  <CaptureRow key={c.id} capture={c} categories={categories} />
                ))}
              </ul>
            ) : (
              <EmptyState icon={MessageSquareText} title="Nothing waiting" body="Messages we couldn't match to an account or read for sure wait here for you." />
            )
          }
        </QueryState>
      </div>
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
