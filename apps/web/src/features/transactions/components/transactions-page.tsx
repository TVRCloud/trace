import { ToolbarControls } from "@/components/layout/toolbar-controls";
import { keepPreviousData, useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { addDays } from "@trace/shared/accounts";
import { startOfMonth, startOfWeek } from "@trace/shared/dates";
import type { TransactionType } from "@trace/shared/transactions";
import { ArrowDownUp, Search, X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Toolbar } from "@/components/layout/toolbar";
import { Button } from "@/components/ui/button";
import { Segmented } from "@/components/ui/segmented";
import { Input } from "@/components/ui/input";
import { AccountPicker } from "@/components/pickers/account-picker";
import { NativeSelect } from "@/components/ui/native-select";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useToday } from "@/hooks/use-today";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { overviewQuery } from "@/lib/overview";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { useOutbox } from "@/lib/outbox";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { transactionsQuery } from "@/lib/transactions";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { cn } from "@/lib/utils";
import { useDebounced } from "../hooks/use-debounced";
import { monthSubtitle } from "../utils/month-subtitle";
import { MonthAside } from "./month-aside";
import { ListEnd } from "./list-end";
import { ReviewBanner } from "./review-banner";
import { TransactionDetail } from "./transaction-detail";
import { TransactionList } from "./transaction-list";

type Range = "any" | "week" | "month" | "30d";
const TYPES: { value: TransactionType | ""; label: string }[] = [
  { value: "", label: "All" },
  { value: "expense", label: "Spent" },
  { value: "income", label: "Received" },
  { value: "transfer", label: "Moved" },
];
const EMPTY: Record<string, string> = { "": "No transactions yet", expense: "No spending yet", income: "No income yet", transfer: "No transfers yet" };

/**
 * Transactions (direction B): from 80rem a sticky month aside (figures, where it went) beside the list; the month's totals in the header, a filter toolbar (search, All / Spent / Received /
 * Moved, account, category, dates), then one continuous list by day with sticky day headers and each day's net,
 * more as you scroll. Opening a row shows it as a receipt (Edit turns that into the form) in the detail sheet (a right
 * sheet from 64rem, a dialog, a bottom sheet on a phone); the list always keeps its full width.
 */
export function TransactionsPage({ accountId: initialAccount, initialSearch, initialCategoryId, openId }: { accountId?: string; initialSearch?: string; initialCategoryId?: string; openId?: string }) {
  const navigate = useNavigate({ from: "/transactions" });
  const { openNewEntry } = useShell();
  const settings = useQuery(settingsQuery).data ?? FALLBACK_SETTINGS;
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const { mask } = useHideBalance();
  const totals = useQuery(overviewQuery).data;
  const [search, setSearch] = useState(initialSearch ?? "");
  const [type, setType] = useState<TransactionType | "">("");
  const [accountId, setAccountId] = useState(initialAccount ?? "");
  const [categoryId, setCategoryId] = useState(initialCategoryId ?? "");
  const [range, setRange] = useState<Range>("any");
  const q = useDebounced(search.trim());
  const today = useToday();
  const from = range === "week" ? startOfWeek(today, settings.weekStartsOn) : range === "month" ? startOfMonth(today) : range === "30d" ? addDays(today, -29) : undefined;
  // A new search or filter keeps the current rows on screen (dimmed) until the new ones arrive: no flash to a skeleton.
  const list = useInfiniteQuery({
    ...transactionsQuery({ q: q || undefined, type: type || undefined, accountId: accountId || undefined, categoryId: categoryId || undefined, from }),
    placeholderData: keepPreviousData,
  });
  const items = list.data?.pages.flatMap((p) => p.items) ?? [];
  const accountMap = new Map((accounts.data ?? []).map((a) => [a.id, a]));
  const categoryMap = new Map((categories.data ?? []).map((c) => [c.id, c]));
  const filtered = !!(q || type || accountId || categoryId || from);

  // Saves waiting for the connection: new ones on top, edits marked on their rows (issue #56).
  const pending = usePendingWrites("transaction");
  // Failed edits are listed too, so they can be fixed; waiting edits only show on their row.
  const outbox = useOutbox();
  const waiting = [...pending.creates, ...outbox.filter((e) => e.kind === "transaction.update" && e.status === "failed")];
  // "Couldn't save, tap to fix" reopens the form with what was typed.
  const [fix, setFix] = useState<OutboxEntry | null>(null);

  // The open row lives in the URL (?open=), so reload, back and a shared link keep it. It is shown from the loaded
  // list at once and fetched on its own, so a filter that hides it keeps the form open.
  const gate = useUnsavedGate(!!openId || !!fix);
  // Which open row is in its form; another row (or back and forward) opens as a receipt again.
  const [editingId, setEditingId] = useState<string | null>(null);
  const editing = !!fix || (!!openId && editingId === openId);
  const open = (id: string | undefined) => {
    setFix(null);
    setEditingId(null);
    // resetScroll: false, or the router scrolls the page to the top on every open and close (it treats ?open= as a new page).
    void navigate({ search: (prev) => ({ ...prev, open: id }), replace: true, resetScroll: false });
  };

  // After a delete the detail closes and the deleted row goes: focus the list, not the page body. Late, so it wins
  // over the dialog's own focus return on a narrow window.
  const listRef = useRef<HTMLDivElement>(null);
  const deleted = () => {
    open(undefined);
    window.setTimeout(() => listRef.current?.focus(), 80);
  };

  // Load the next page when the end of the list comes into view.
  const end = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const node = end.current;
    if (!node) return;
    const observer = new IntersectionObserver((entries) => {
      if (entries[0]?.isIntersecting && list.hasNextPage && !list.isFetchingNextPage) void list.fetchNextPage();
    }, { rootMargin: "600px" });
    observer.observe(node);
    return () => observer.disconnect();
  }, [list]);

  const clear = () => {
    setSearch("");
    setType("");
    setAccountId("");
    setCategoryId("");
    setRange("any");
  };

  const detail =
    openId || fix ? (
      <TransactionDetail
        openId={openId}
        fix={fix}
        editing={editing}
        sending={!!openId && pending.pendingIds.has(openId)}
        onEdit={() => setEditingId(openId ?? null)}
        onBack={() => gate.ask(() => setEditingId(null))}
        onSaved={() => setEditingId(null)}
        onClose={() => open(undefined)}
        onDeleted={deleted}
        onDirtyChange={gate.setUnsaved}
      />
    ) : null;
  const detailTitle = editing ? "Edit transaction" : "Transaction";
  const detailText = editing ? "Change anything; balances follow." : undefined;

  return (
    <>
      <PageHeader money title="Transactions" subtitle={totals ? mask(monthSubtitle(totals.today, totals.month)) : "Your payments, newest first."} />
      <UnsentDraftPrompt draftKey="transaction.new" what="entry" onRestore={() => openNewEntry()} />
      <div className="grid min-w-0 items-start gap-4.5 xl:grid-cols-[minmax(0,1fr)_clamp(18rem,22vw,24rem)]">
        <div className="flex min-w-0 flex-col gap-4.5">
          <ReviewBanner />
          <Toolbar aria-label="Filter transactions">
            <div className="relative min-w-[min(100%,16rem)] flex-[1_1_100%] @4xl:flex-[1_1_16rem]">
              <Search className="pointer-events-none absolute top-1/2 left-3.5 size-4.5 -translate-y-1/2 text-ink3" aria-hidden="true" />
              <Input type="search" aria-label="Search transactions" placeholder="Search payee, note or amount" value={search} onChange={(e) => setSearch(e.target.value)} className="h-10 bg-card2 pl-10 pointer-coarse:h-11" />
            </div>
            <ToolbarControls>
              <Segmented size="sm" label="Type" value={type} options={TYPES} onChange={setType} />
              <AccountPicker label="Account" variant="pill" anyLabel="All accounts" accounts={accounts.data ?? []} value={accountId} onChange={setAccountId} />
              <NativeSelect aria-label="Category" value={categoryId} onChange={(e) => setCategoryId(e.target.value)} variant="pill" className="bg-card2">
                <option value="">Category</option>
                {(categories.data ?? []).filter((c) => c.archivedAt === null).map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.name}
                  </option>
                ))}
              </NativeSelect>
              <NativeSelect aria-label="Dates" value={range} onChange={(e) => setRange(e.target.value as Range)} variant="pill" className="bg-card2">
                <option value="any">Any time</option>
                <option value="week">This week</option>
                <option value="month">This month</option>
                <option value="30d">Last 30 days</option>
              </NativeSelect>
              {filtered ? (
                <Button variant="ghost" onClick={clear}>
                  <X /> Clear
                </Button>
              ) : null}
            </ToolbarControls>
          </Toolbar>

          <PendingWrites entries={waiting} onFix={(entry) => gate.ask(() => setFix(entry))} />
          <QueryState query={list} what="load your transactions" skeleton={
              <Card as="div" padding="list">
                <SkeletonRows groups={[4, 3]} cells={2} dense rail label="Loading transactions" />
              </Card>
            }>
            {() =>
              items.length === 0 ? (
                filtered ? (
                  <EmptyState icon={Search} title="No matches" body="Nothing fits this search and these filters." action={<Button variant="secondary" onClick={clear}>Clear filters</Button>} />
                ) : (
                  <EmptyState icon={ArrowDownUp} title={EMPTY[type] ?? EMPTY[""]!} body="Add what you spend and receive, and it shows here by day." action={<Button onClick={() => openNewEntry()}>New entry</Button>} />
                )
              ) : (
                <Card as="div" padding="list" ref={listRef} tabIndex={-1} role="region" aria-label="Transactions list" className={cn("outline-none transition-opacity", list.isPlaceholderData && "opacity-60")} aria-busy={list.isPlaceholderData || undefined}>
                  <TransactionList items={items} categories={categoryMap} accounts={accountMap} selectedId={fix ? undefined : openId} sendingIds={pending.pendingIds} onOpen={(t) => gate.ask(() => open(t.id))} />
                  <div ref={end} className="px-5 py-4 text-center text-footnote text-ink2">
                    <ListEnd loading={list.isFetchingNextPage} more={list.hasNextPage} failed={list.isFetchNextPageError} retry={() => void list.fetchNextPage()} />
                  </div>
                </Card>
              )
            }
          </QueryState>
        </div>
        <MonthAside categoryId={categoryId} onPickCategory={setCategoryId} />
      </div>
      <DetailDialog open={detail !== null} title={detailTitle} description={detailText} onClose={() => open(undefined)} gate={gate} itemKey={fix?.key ?? openId}>
        {detail}
      </DetailDialog>
    </>
  );
}
