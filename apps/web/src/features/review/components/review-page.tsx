import { useQuery } from "@tanstack/react-query";
import { Check, CheckCheck, MessageSquareText } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { categoriesQuery } from "@/lib/categories";
import { reviewQuery } from "../api/review-api";
import { useReviewActions } from "../hooks/use-review-actions";
import { CaptureRow } from "./capture-row";
import { NeedsReviewRow } from "./needs-review-row";

/**
 * Review (old reconcile): "Needs review" holds payments read from your bank
 * messages, to confirm, re-file, or remove as "Not mine" or a duplicate;
 * "Couldn't match" holds messages to turn into a payment or discard.
 */
export function ReviewPage() {
  const query = useQuery(reviewQuery);
  const [tab, setTab] = useState<"needs" | "match">("needs");
  const actions = useReviewActions();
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
            <Button variant="secondary" onClick={() => actions.confirmAll.mutate()} disabled={actions.confirmAll.isPending}>
              <CheckCheck /> Confirm all
            </Button>
          ) : null
        }
      />
      <div className="flex max-w-3xl flex-col gap-4">
        <Tabs value={tab} onValueChange={(v) => setTab(v as "needs" | "match")}>
          <TabsList className="h-11 p-1">
            <TabsTrigger value="needs" className="px-4">Needs review{needs.length ? ` (${needs.length})` : ""}</TabsTrigger>
            <TabsTrigger value="match" className="px-4">Couldn't match{match.length ? ` (${match.length})` : ""}</TabsTrigger>
          </TabsList>
        </Tabs>
        {query.isPending ? (
          <Skeleton className="h-64 rounded-xl" />
        ) : query.isError ? (
          <div className="flex flex-col items-start gap-3">
            <InlineMessage warn message="Review didn't load. Check your connection and try again." />
            <Button variant="secondary" onClick={() => void query.refetch()}>
              Try again
            </Button>
          </div>
        ) : tab === "needs" ? (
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
        )}
      </div>
    </>
  );
}
