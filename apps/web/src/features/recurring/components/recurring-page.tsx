import { useQuery } from "@tanstack/react-query";
import type { RecurringSeries } from "@trace/shared/recurring";
import { CalendarClock, Plus } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { MasterDetail } from "@/components/layout/master-detail";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { useRecurringActions } from "@/hooks/use-recurring-actions";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useToday } from "@/hooks/use-today";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { categoriesQuery } from "@/lib/categories";
import { useOutbox } from "@/lib/outbox";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { recurringQuery } from "@/lib/recurring";
import { groupSeries } from "@/lib/recurring-view";
import type { RecurringFormValues } from "../utils/recurring-form";
import { type RecurringDialogState, RecurringForm, recurringHeading } from "./recurring-form";
import { RecurringRow } from "./recurring-row";

/** Bills: what is due now, what is coming up, paused and ended series. Open one to edit it. */
export function RecurringPage() {
  const query = useQuery(recurringQuery);
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const [dialog, setDialog] = useState<RecurringDialogState>(null);
  // A queued save that failed, reopened with what was typed ("Couldn't save, tap to fix", issue #56).
  const [fix, setFix] = useState<OutboxEntry | null>(null);
  const pending = usePendingWrites("recurring");
  const outbox = useOutbox();
  const waiting = [...pending.creates, ...outbox.filter((e) => e.kind === "recurring.update" && e.status === "failed")];
  const gate = useUnsavedGate(!!dialog || !!fix);
  const close = () => {
    setDialog(null);
    setFix(null);
  };
  const { post, skip } = useRecurringActions();
  const today = useToday();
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
              sending={pending.pendingIds.has(s.id)}
              onOpen={() => gate.ask(() => { setFix(null); setDialog({ mode: "edit", series: s }); })}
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
        title="Bills"
        back={{ to: "/plan", label: "Back to Plan" }}
        subtitle="And other repeating payments: rent, subscriptions, salary."
        actions={
          <Button onClick={() => gate.ask(() => { setFix(null); setDialog({ mode: "create" }); })}>
            <Plus /> <span className="max-sm:sr-only">Add</span>
          </Button>
        }
      />
      <UnsentDraftPrompt draftKey="recurring.new" what="bill" open={!!dialog || !!fix} onRestore={() => setDialog({ mode: "create" })} />
      <MasterDetail
        title={dialog ? recurringHeading(dialog) : fix ? "Fix and save" : "Bill or repeat"}
        description="What it is, how often, and whether Trace adds it for you."
        detailKey={fix ? fix.key : dialog ? (dialog.mode === "edit" ? dialog.series.id : "new") : undefined}
        detail={
          fix ? (
            <RecurringForm
              key={fix.key}
              series={fix.kind === "recurring.update" ? items.find((s) => s.id === fix.entityId) : undefined}
              initialValues={fix.draft as RecurringFormValues}
              outboxKey={fix.key}
              createId={fix.kind === "recurring.create" ? (fix.entityId ?? undefined) : undefined}
              onDone={close}
              onDirtyChange={gate.setUnsaved}
            />
          ) : dialog ? (
            <RecurringForm key={dialog.mode === "edit" ? dialog.series.id : "new"} series={dialog.mode === "edit" ? dialog.series : undefined} onDone={close} onDirtyChange={gate.setUnsaved} />
          ) : null
        }
        onClose={close}
        gate={gate}
        emptyIcon={CalendarClock}
        emptyTitle="Pick a bill"
        emptyBody="Open one to change it, pause it or delete it, or add a new one."
      >
        <div className="flex max-w-3xl flex-col gap-4">
          <PendingWrites entries={waiting} onFix={(entry) => gate.ask(() => { setDialog(null); setFix(entry); })} />
          <QueryState
            query={query}
            what="load your bills"
            skeleton={<SkeletonRows count={6} label="Loading your bills" className="rounded-xl bg-card p-2 ring-1 ring-line2" />}
            isEmpty={(list) => list.length === 0}
            empty={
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
            }
          >
            {() => (
              <>
                {section("Due now", groups.due, true)}
                {section("Coming up", groups.upcoming)}
                {section("Paused", groups.paused)}
                {section("Ended", groups.ended)}
              </>
            )}
          </QueryState>
        </div>
      </MasterDetail>
    </>
  );
}
