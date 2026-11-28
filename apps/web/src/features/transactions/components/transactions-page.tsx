import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import { addDays, localDate } from "@trace/shared/accounts";
import { startOfMonth, startOfWeek } from "@trace/shared/dates";
import type { Transaction, TransactionType } from "@trace/shared/transactions";
import { ReceiptText, Search, X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { transactionsQuery } from "@/lib/transactions";
import { cn } from "@/lib/utils";
import { useDebounced } from "../hooks/use-debounced";
import { TransactionForm } from "./transaction-form";
import { TransactionList } from "./transaction-list";

type Range = "any" | "week" | "month" | "30d";
const TYPES: { value: TransactionType | ""; label: string }[] = [
  { value: "", label: "All" },
  { value: "expense", label: "Spent" },
  { value: "income", label: "Income" },
  { value: "transfer", label: "Moved" },
];
const EMPTY: Record<string, string> = { "": "No transactions yet", expense: "No spending yet", income: "No income yet", transfer: "No transfers yet" };
const selectClass = "h-10 rounded-full bg-card px-4 text-footnote font-semibold text-ink ring-1 ring-line2 outline-none focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * Transactions (old Activity tab): search, Spent / Income / Moved, account,
 * category and date filters, rows by day with each day's net, more as you
 * scroll. Opening a row edits it.
 */
export function TransactionsPage({ accountId: initialAccount }: { accountId?: string }) {
  const { openNewEntry } = useShell();
  const settings = useQuery(settingsQuery).data ?? FALLBACK_SETTINGS;
  const accounts = useQuery(accountsQuery);
  const categories = useQuery(categoriesQuery);
  const [search, setSearch] = useState("");
  const [type, setType] = useState<TransactionType | "">("");
  const [accountId, setAccountId] = useState(initialAccount ?? "");
  const [categoryId, setCategoryId] = useState("");
  const [range, setRange] = useState<Range>("any");
  const [editing, setEditing] = useState<Transaction | null>(null);
  const q = useDebounced(search.trim());
  const today = localDate();
  const from = range === "week" ? startOfWeek(today, settings.weekStartsOn) : range === "month" ? startOfMonth(today) : range === "30d" ? addDays(today, -29) : undefined;
  const list = useInfiniteQuery(transactionsQuery({ q: q || undefined, type: type || undefined, accountId: accountId || undefined, categoryId: categoryId || undefined, from }));
  const items = list.data?.pages.flatMap((p) => p.items) ?? [];
  const accountMap = new Map((accounts.data ?? []).map((a) => [a.id, a]));
  const categoryMap = new Map((categories.data ?? []).map((c) => [c.id, c]));
  const filtered = !!(q || type || accountId || categoryId || from);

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

  return (
    <>
      <PageHeader title="Transactions" />
      <div className="flex max-w-4xl flex-col gap-4">
        <div className="relative">
          <Search className="pointer-events-none absolute top-1/2 left-4 size-4.5 -translate-y-1/2 text-ink3" aria-hidden="true" />
          <Input type="search" aria-label="Search transactions" placeholder="Search transactions" value={search} onChange={(e) => setSearch(e.target.value)} className="bg-card pl-11" />
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <div role="radiogroup" aria-label="Type" className="flex gap-1 rounded-full bg-card p-1 ring-1 ring-line2">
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
          <select aria-label="Account" value={accountId} onChange={(e) => setAccountId(e.target.value)} className={selectClass}>
            <option value="">All accounts</option>
            {(accounts.data ?? []).map((a) => (
              <option key={a.id} value={a.id}>
                {a.name}
              </option>
            ))}
          </select>
          <select aria-label="Category" value={categoryId} onChange={(e) => setCategoryId(e.target.value)} className={selectClass}>
            <option value="">Category</option>
            {(categories.data ?? []).filter((c) => c.archivedAt === null).map((c) => (
              <option key={c.id} value={c.id}>
                {c.name}
              </option>
            ))}
          </select>
          <select aria-label="Dates" value={range} onChange={(e) => setRange(e.target.value as Range)} className={selectClass}>
            <option value="any">Any time</option>
            <option value="week">This week</option>
            <option value="month">This month</option>
            <option value="30d">Last 30 days</option>
          </select>
          {filtered ? (
            <Button variant="ghost" size="sm" onClick={clear}>
              <X /> Clear
            </Button>
          ) : null}
        </div>

        {list.isPending ? (
          <div aria-busy="true" aria-label="Loading transactions" className="flex flex-col gap-3">
            {[0, 1, 2].map((i) => (
              <Skeleton key={i} className="h-40 rounded-xl" />
            ))}
          </div>
        ) : list.isError ? (
          <div className="flex flex-col items-start gap-3">
            <InlineMessage warn message="Your transactions didn't load. Check your connection and try again." />
            <Button variant="secondary" onClick={() => void list.refetch()}>
              Try again
            </Button>
          </div>
        ) : items.length === 0 ? (
          filtered ? (
            <EmptyState icon={Search} title="No matches" body="Nothing fits this search and these filters." action={<Button variant="secondary" onClick={clear}>Clear filters</Button>} />
          ) : (
            <EmptyState icon={ReceiptText} title={EMPTY[type] ?? EMPTY[""]!} body="Add what you spend and receive, and it shows here by day." action={<Button onClick={openNewEntry}>New entry</Button>} />
          )
        ) : (
          <>
            <TransactionList items={items} categories={categoryMap} accounts={accountMap} onOpen={setEditing} />
            <div ref={end} className="py-4 text-center text-footnote text-ink2">
              <ListEnd loading={list.isFetchingNextPage} more={list.hasNextPage} failed={list.isFetchNextPageError} retry={() => void list.fetchNextPage()} />
            </div>
          </>
        )}
      </div>

      <Dialog open={!!editing} onOpenChange={(open) => (open ? null : setEditing(null))}>
        {editing ? (
          <DialogContent className="max-h-[92dvh] w-[min(100%-2rem,34rem)] overflow-y-auto sm:max-w-[34rem] max-sm:top-auto max-sm:bottom-0 max-sm:w-full max-sm:max-w-full max-sm:translate-y-0 max-sm:rounded-b-none">
            <DialogHeader>
              <DialogTitle className="text-title2">Edit transaction</DialogTitle>
              <DialogDescription className="text-body-sm text-ink2">Change anything; balances follow.</DialogDescription>
            </DialogHeader>
            <TransactionForm key={editing.id} transaction={editing} onDone={() => setEditing(null)} />
          </DialogContent>
        ) : null}
      </Dialog>
    </>
  );
}

/** The foot of the list: loading, a retry when the next page failed, or "That's everything". */
function ListEnd({ loading, more, failed, retry }: { loading: boolean; more: boolean; failed: boolean; retry: () => void }) {
  if (loading) return <>Loading more…</>;
  if (failed)
    return (
      <Button variant="ghost" size="sm" onClick={retry}>
        Couldn't load more transactions. Try again
      </Button>
    );
  return more ? null : <>That's everything</>;
}
