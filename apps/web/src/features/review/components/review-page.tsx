import { useQuery } from "@tanstack/react-query";
import { dayLabel, groupByDay } from "@trace/shared/transactions";
import { Check, CheckCheck, MessageSquareText } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { ListGroupHeader } from "@/components/layout/list-group-header";
import { PageHeader } from "@/components/layout/page-header";
import { Toolbar } from "@/components/layout/toolbar";
import { Button } from "@/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useCanWrite } from "@/hooks/use-can-write";
import { useToday } from "@/hooks/use-today";
import { categoriesQuery } from "@/lib/categories";
import { reviewQuery } from "../api/review-api";
import { useReviewActions } from "../hooks/use-review-actions";
import { CaptureRow } from "./capture-row";
import { ConfirmAllDialog } from "./confirm-all-dialog";
import { NeedsReviewRow } from "./needs-review-row";

/**
 * Review (old reconcile), direction B: the same list language as Transactions. "Needs review" holds payments read from
 * your bank messages, grouped by day in one list; each row shows what was parsed and where it came from, with Confirm,
 * Edit, Not mine and Mark duplicate right on it. "Couldn't match" holds messages to turn into a payment or discard,
 * each with its fields inline. Nothing opens in a side panel: the list has the whole width.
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
  const today = useToday();

  const needsList = needs.length ? (
    <Card as="div" padding="list">
      {groupByDay(needs).map((day) => (
        <section key={day.date} aria-label={dayLabel(day.date, today)}>
          <ListGroupHeader title={dayLabel(day.date, today)} sticky />
          <ul className="flex flex-col">
            {day.items.map((t) => (
              <NeedsReviewRow key={t.id} item={t} categories={categories} />
            ))}
          </ul>
        </section>
      ))}
    </Card>
  ) : (
    <EmptyState icon={Check} title="All caught up" body="Payments read from your bank messages show here until you confirm them." />
  );

  const matchList = match.length ? (
    <Card padding="list" className="max-w-[56rem]">
      <ul className="flex flex-col">
        {match.map((c) => (
          <CaptureRow key={c.id} capture={c} categories={categories} />
        ))}
      </ul>
    </Card>
  ) : (
    <EmptyState icon={MessageSquareText} title="Nothing waiting" body="Messages we couldn't match to an account or read for sure wait here for you." />
  );

  return (
    <>
      <PageHeader
        title="Review"
        back={{ to: "/transactions", label: "Back to Transactions" }}
        subtitle="Payments read from your bank messages."
        actions={
          tab === "needs" && needs.length > 1 ? (
            <Button variant="secondary" onClick={() => setAsking(true)} disabled={actions.confirmAll.isPending || !canWrite} title={reason}>
              <CheckCheck /> Confirm all
            </Button>
          ) : null
        }
      />
      <div className="flex flex-col gap-4.5">
        {reason && tab === "needs" && needs.length > 1 ? <p className="text-footnote text-ink2">{reason}</p> : null}
        <Toolbar aria-label="Filter Review">
          <Tabs value={tab} onValueChange={(v) => setTab(v as "needs" | "match")}>
            <TabsList>
              <TabsTrigger value="needs">Needs review{needs.length ? ` (${needs.length})` : ""}</TabsTrigger>
              <TabsTrigger value="match">Couldn't match{match.length ? ` (${match.length})` : ""}</TabsTrigger>
            </TabsList>
          </Tabs>
        </Toolbar>
        <QueryState query={query} what="load Review" skeleton={
            <Card padding="list">
              <SkeletonRows count={4} cells={tab === "needs" ? 3 : 0} label="Loading Review" />
            </Card>
          }>
          {() => (tab === "needs" ? needsList : matchList)}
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
