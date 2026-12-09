import { useQuery } from "@tanstack/react-query";
import { localDate } from "@trace/shared/accounts";
import type { RecurringSeries } from "@trace/shared/recurring";
import { CalendarClock, Plus } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { MasterDetail } from "@/components/layout/master-detail";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { useRecurringActions } from "@/hooks/use-recurring-actions";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { categoriesQuery } from "@/lib/categories";
import { recurringQuery } from "@/lib/recurring";
import { groupSeries } from "@/lib/recurring-view";
import { type RecurringDialogState, RecurringForm, recurringHeading } from "./recurring-form";
import { RecurringRow } from "./recurring-row";

/** Bills and recurring: what is due now, what is coming up, paused and ended series. Open one to edit it. */
export function RecurringPage() {
  const query = useQuery(recurringQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const [dialog, setDialog] = useState<RecurringDialogState>(null);
  const gate = useUnsavedGate(!!dialog);
  const { post, skip } = useRecurringActions();
  const today = localDate();
  const items = query.data ?? [];
  const groups = groupSeries(items, today);
  const selectedId = dialog?.mode === "edit" ? dialog.series.id : null;
  const busy = post.isPending || skip.isPending;

  const section = (title: string, list: RecurringSeries[], due = false) =>
    list.length ? (
      <section aria-label={title} className="rounded-xl bg-card p-2 ring-1 ring-line2">
        <h2 className="px-3 pt-2 pb-1 text-headline">{title}</h2>
        <ul>
          {list.map((s) => (
            <RecurringRow
              key={s.id}
              series={s}
              category={categories.get(s.categoryId ?? "")}
              today={today}
              selected={s.id === selectedId}
              busy={busy}
              onOpen={() => gate.ask(() => setDialog({ mode: "edit", series: s }))}
              onPost={due ? () => post.mutate(s) : undefined}
              onSkip={due ? () => skip.mutate(s) : undefined}
            />
          ))}
        </ul>
      </section>
    ) : null;

  return (
    <>
      <PageHeader
        title="Bills and recurring"
        subtitle="Rent, subscriptions, salary: what repeats."
        actions={
          <Button onClick={() => gate.ask(() => setDialog({ mode: "create" }))}>
            <Plus /> <span className="max-sm:sr-only">Add</span>
          </Button>
        }
      />
      <MasterDetail
        title={dialog ? recurringHeading(dialog) : "Bill or repeat"}
        description="What it is, how often, and whether Trace adds it for you."
        detail={
          dialog ? (
            <RecurringForm key={dialog.mode === "edit" ? dialog.series.id : "new"} series={dialog.mode === "edit" ? dialog.series : undefined} onDone={() => setDialog(null)} onDirtyChange={gate.setUnsaved} />
          ) : null
        }
        onClose={() => setDialog(null)}
        gate={gate}
        emptyIcon={CalendarClock}
        emptyTitle="Pick a bill"
        emptyBody="Open one to change it, pause it or delete it, or add a new one."
      >
        <div className="flex max-w-3xl flex-col gap-4">
          {query.isPending ? (
            <Skeleton aria-busy="true" aria-label="Loading your bills" className="h-72 rounded-xl" />
          ) : query.isError ? (
            <div className="flex flex-col items-start gap-3">
              <InlineMessage warn message="Your bills didn't load. Check your connection and try again." />
              <Button variant="secondary" onClick={() => void query.refetch()}>
                Try again
              </Button>
            </div>
          ) : items.length === 0 ? (
            <EmptyState
              icon={CalendarClock}
              title="Nothing repeats yet"
              body="Add rent, a subscription or your salary once, and Trace reminds you when it is due, or adds it for you."
              action={
                <Button onClick={() => gate.ask(() => setDialog({ mode: "create" }))}>
                  <Plus /> Add one
                </Button>
              }
            />
          ) : (
            <>
              {section("Due now", groups.due, true)}
              {section("Coming up", groups.upcoming)}
              {section("Paused", groups.paused)}
              {section("Ended", groups.ended)}
            </>
          )}
        </div>
      </MasterDetail>
    </>
  );
}
