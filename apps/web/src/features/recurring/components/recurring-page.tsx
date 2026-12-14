import { useQuery } from "@tanstack/react-query";
import { formatMoney } from "@trace/shared/money";
import { CalendarClock, Plus } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { DetailPanel } from "@/components/layout/detail-panel";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { useRecurringActions } from "@/hooks/use-recurring-actions";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useToday } from "@/hooks/use-today";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { useWide } from "@/hooks/use-wide";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { useOutbox } from "@/lib/outbox";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { recurringQuery } from "@/lib/recurring";
import { cn } from "@/lib/utils";
import { type BillGroup, groupBills } from "../utils/bill-groups";
import type { RecurringFormValues } from "../utils/recurring-form";
import { type RecurringDialogState, RecurringForm, recurringHeading } from "./recurring-form";
import { BillsSkeleton } from "./bills-skeleton";
import { BillsSummary } from "./bills-summary";
import { RecurringRow } from "./recurring-row";

/** Bills: grouped by when they are due (overdue, next 7 days, later this month, later), then paused and ended. Open one to edit it. */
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
  const groups = groupBills(items, today);
  const accounts = new Map((useQuery(accountsQuery).data ?? []).map((a) => [a.id, a]));
  const { mask } = useHideBalance();
  const wide = useWide();
  const selectedId = dialog?.mode === "edit" ? dialog.series.id : null;
  const busy = post.isPending || skip.isPending;

  const section = (g: BillGroup) => (
    <section key={g.id} aria-labelledby={`bills-${g.id}`} className="rounded-lg bg-card p-3 ring-1 ring-line2">
      <div className="flex items-baseline justify-between gap-3 px-3 pt-2 pb-1">
        <h2 id={`bills-${g.id}`} className="text-headline">
          {g.title} <span className="tabular text-footnote font-normal text-ink2">{g.items.length}</span>
        </h2>
        {g.total > 0 && g.id !== "paused" && g.id !== "ended" ? <p className="tabular text-footnote text-ink2">{mask(`${formatMoney(g.total, { whole: true })} to pay`)}</p> : null}
      </div>
      <ul>
        {g.items.map((s) => {
          const due = g.id === "overdue" || (g.id === "week" && (s.nextDue ?? "") <= today);
          return (
            <RecurringRow
              key={s.id}
              series={s}
              category={categories.get(s.categoryId ?? "")}
              account={accounts.get(s.accountId)}
              today={today}
              selected={s.id === selectedId}
              busy={busy}
              sending={pending.pendingIds.has(s.id)}
              onOpen={() => open({ mode: "edit", series: s })}
              onPost={due ? () => post.mutate(s) : undefined}
              onSkip={due ? () => skip.mutate(s) : undefined}
            />
          );
        })}
      </ul>
    </section>
  );
  const open = (state: NonNullable<RecurringDialogState>) =>
    gate.ask(() => {
      setFix(null);
      setDialog(state);
    });
  const detailKey = fix ? fix.key : dialog ? (dialog.mode === "edit" ? dialog.series.id : "new") : undefined;
  const detailTitle = dialog ? recurringHeading(dialog) : "Fix and save";
  const detail = fix ? (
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
  ) : null;
  const description = "What it is, how often, and whether Trace adds it for you.";

  return (
    <>
      <PageHeader
        title="Bills"
        back={{ to: "/plan", label: "Back to Plan" }}
        subtitle="And other repeating payments: rent, subscriptions, salary."
        actions={
          <Button onClick={() => open({ mode: "create" })}>
            <Plus /> <span className="max-sm:sr-only">Add</span>
          </Button>
        }
      />
      <UnsentDraftPrompt draftKey="recurring.new" what="bill" open={!!dialog || !!fix} onRestore={() => setDialog({ mode: "create" })} />
      {/* With a bill open on a wide window its form sits beside the list, as a direct grid child so it can stick. */}
      <div className={cn("grid grid-cols-1 items-start gap-4.5", wide && detail && "lg:grid-cols-[minmax(0,1fr)_clamp(24rem,30vw,34rem)]")}>
        <div className="flex min-w-0 flex-col gap-4.5">
          <PendingWrites entries={waiting} onFix={(entry) => gate.ask(() => { setDialog(null); setFix(entry); })} />
          <QueryState
            query={query}
            what="load your bills"
            skeleton={<BillsSkeleton />}
            isEmpty={(list) => list.length === 0}
            empty={
              <EmptyState
                layout="inline"
                icon={CalendarClock}
                title="Nothing repeats yet"
                body="Add rent, a subscription or your salary once, and Trace reminds you when it is due, or adds it for you."
                action={
                  <Button onClick={() => open({ mode: "create" })}>
                    <Plus /> Add one
                  </Button>
                }
              />
            }
          >
            {() => (
              <>
                <BillsSummary groups={groups} />
                {groups.map(section)}
              </>
            )}
          </QueryState>
        </div>
        {wide && detail ? (
          <DetailPanel title={detailTitle} description={description} onClose={close} gate={gate} itemKey={detailKey}>
            {detail}
          </DetailPanel>
        ) : null}
      </div>
      <DetailDialog open={!wide && detail !== null} title={detailTitle} description={description} onClose={close} gate={gate}>
        {detail}
      </DetailDialog>
    </>
  );
}
