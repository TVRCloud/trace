import { keepPreviousData, useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { addDays } from "@trace/shared/accounts";
import { startOfMonth, startOfWeek } from "@trace/shared/dates";
import type { TransactionType } from "@trace/shared/transactions";
import { ReceiptText, Search, X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { DetailPanel } from "@/components/layout/detail-panel";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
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
import { usePanelRoom } from "../hooks/use-panel-room";
import { monthSubtitle } from "../utils/month-subtitle";
import { ListEnd } from "./list-end";
import { ListSkeleton } from "./list-skeleton";
import { ReviewBanner } from "./review-banner";
import { TransactionDetail } from "./transaction-detail";
import { TransactionList } from "./transaction-list";

type Range = "any" | "week" | "month" | "30d";
const TYPES: { value: TransactionType | ""; label: string }[] = [
  { value: "", label: "All" },
  { value: "expense", label: "Spent" },
  { value: "income", label: "Income" },
  { value: "transfer", label: "Moved" },
];
const EMPTY: Record<string, string> = { "": "No transactions yet", expense: "No spending yet", income: "No income yet", transfer: "No transfers yet" };

/**
 * Transactions (direction B): the month's totals in the header, a filter toolbar (search, All / Spent / Income /
 * Moved, account, category, dates), then one continuous list by day with sticky day headers and each day's net,
 * more as you scroll. Opening a row shows it as a receipt (Edit turns that into the form) in a panel beside the list
 * from 64rem, or in a dialog (a bottom sheet on a phone) on a narrower window. Nothing open: the list has the width.
 */
export function TransactionsPage({ accountId: initialAccount, openId }: { accountId?: string; openId?: string }) {
  const navigate = useNavigate({ from: "/transactions" });
  const { openNewEntry } = useShell();
  const settings = useQuery(settingsQuery).data ?? FALLBACK_SETTINGS;
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const { mask } = useHideBalance();
  const totals = useQuery(overviewQuery).data;
  const room = usePanelRoom();
  const [search, setSearch] = useState("");
  const [type, setType] = useState<TransactionType | "">("");
  const [accountId, setAccountId] = useState(initialAccount ?? "");
  const [categoryId, setCategoryId] = useState("");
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
  const sideBySide = room && detail !== null;

  return (
    <>
      <PageHeader title="Transactions" subtitle={totals ? mask(monthSubtitle(totals.today, totals.month)) : undefined} />
      <UnsentDraftPrompt draftKey="transaction.new" what="entry" onRestore={() => openNewEntry()} />
      <div className={cn("grid items-start gap-6", sideBySide ? "grid-cols-[minmax(0,1fr)_clamp(22rem,30vw,32rem)]" : "grid-cols-1")}>
        <div className="flex min-w-0 flex-col gap-4.5">
          <ReviewBanner />
          <div className="flex flex-wrap items-center gap-2 rounded-lg bg-card p-3 ring-1 ring-line2">
            <div className="relative min-w-0 flex-[1_1_14rem]">
              <Search className="pointer-events-none absolute top-1/2 left-3.5 size-4.5 -translate-y-1/2 text-ink3" aria-hidden="true" />
              <Input type="search" aria-label="Search transactions" placeholder="Search payee, note or amount" value={search} onChange={(e) => setSearch(e.target.value)} className="h-10 bg-card2 pl-10" />
            </div>
            <div role="radiogroup" aria-label="Type" className="flex gap-1 rounded-full bg-card2 p-1">
              {TYPES.map((t) => (
                <button
                  key={t.value}
                  type="button"
                  role="radio"
                  aria-checked={type === t.value}
                  onClick={() => setType(t.value)}
                  className={cn("h-8 rounded-full px-3.5 text-footnote font-semibold outline-none focus-visible:ring-3 focus-visible:ring-ring/40", type === t.value ? "bg-primary text-primary-foreground" : "text-ink2 hover:text-ink")}
                >
                  {t.label}
                </button>
              ))}
            </div>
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
              <Button variant="ghost" size="sm" onClick={clear}>
                <X /> Clear
              </Button>
            ) : null}
          </div>

          <PendingWrites entries={waiting} onFix={(entry) => gate.ask(() => setFix(entry))} />
          <QueryState query={list} what="load your transactions" skeleton={<ListSkeleton label="Loading transactions" />}>
            {() =>
              items.length === 0 ? (
                filtered ? (
                  <EmptyState icon={Search} title="No matches" body="Nothing fits this search and these filters." action={<Button variant="secondary" onClick={clear}>Clear filters</Button>} />
                ) : (
                  <EmptyState icon={ReceiptText} title={EMPTY[type] ?? EMPTY[""]!} body="Add what you spend and receive, and it shows here by day." action={<Button onClick={() => openNewEntry()}>New entry</Button>} />
                )
              ) : (
                <div ref={listRef} tabIndex={-1} role="region" aria-label="Transactions list" className={cn("rounded-lg bg-card ring-1 ring-line2 outline-none transition-opacity", list.isPlaceholderData && "opacity-60")} aria-busy={list.isPlaceholderData || undefined}>
                  <TransactionList items={items} categories={categoryMap} accounts={accountMap} selectedId={fix ? undefined : openId} sendingIds={pending.pendingIds} onOpen={(t) => gate.ask(() => open(t.id))} />
                  <div ref={end} className="px-5 py-4 text-center text-footnote text-ink2">
                    <ListEnd loading={list.isFetchingNextPage} more={list.hasNextPage} failed={list.isFetchNextPageError} retry={() => void list.fetchNextPage()} />
                  </div>
                </div>
              )
            }
          </QueryState>
        </div>
        {sideBySide ? (
          <DetailPanel title={detailTitle} description={detailText} onClose={() => open(undefined)} gate={gate} itemKey={fix?.key ?? openId}>
            {detail}
          </DetailPanel>
        ) : null}
      </div>
      {room ? null : (
        <DetailDialog open={detail !== null} title={detailTitle} description={detailText} onClose={() => open(undefined)} gate={gate}>
          {detail}
        </DetailDialog>
      )}
    </>
  );
}
