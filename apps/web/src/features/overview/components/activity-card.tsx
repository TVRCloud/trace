import { useInfiniteQuery, useQuery } from "@tanstack/react-query";
import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { ArrowDownUp, Search, SlidersHorizontal } from "lucide-react";
import { Link } from "@tanstack/react-router";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { Panel, PanelHeader } from "@/components/layout/panel";
import { PanelSkeleton, PanelState, TitleBone } from "@/components/layout/panel-state";
import { Skeleton } from "@/components/ui/skeleton";
import { Table, TableBody, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useShell } from "@/components/layout/shell-context";
import { settingsQuery } from "@/lib/settings";
import { transactionsQuery } from "@/lib/transactions";
import { ACTIVITY_TABS, ACTIVITY_TAB_LABELS, type ActivityTab, filterActivity } from "../utils/activity";
import { ActivityListItem } from "./activity-list-item";
import { ActivityRow } from "./activity-row";

/** How many of the newest payments the table loads (one request). */
const ROWS = 12;
const HEAD = "h-10 px-3 text-caption2 font-semibold";

/** Why a tab shows nothing: the search found none, or, on To review, what waits in Review (the table holds only the newest payments). */
function NoRows({ tab, searching, reviewCount }: { tab: ActivityTab; searching: boolean; reviewCount: number }) {
  if (tab === "review" && !searching) {
    return reviewCount > 0 ? (
      <p role="status" className="px-3 py-6 text-center text-body-sm text-ink2">
        None of the newest payments need a check, but {reviewCount === 1 ? "1 payment waits" : `${reviewCount} payments wait`} in{" "}
        <Link to="/review" className="rounded-sm font-semibold text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
          Review
        </Link>
        .
      </p>
    ) : (
      <p role="status" className="px-3 py-6 text-center text-body-sm text-ink2">
        Nothing to review. You're all caught up.
      </p>
    );
  }
  return (
    <p role="status" className="px-3 py-6 text-center text-body-sm text-ink2">
      Nothing matches. Try another tab or search.
    </p>
  );
}

function ActivitySkeleton() {
  return (
    <PanelSkeleton label="Loading recent activity" className="@5xl:col-span-1">
      <TitleBone className="w-[30%]" />
      {[0, 1, 2, 3, 4].map((i) => (
        <Skeleton key={i} className="h-12" />
      ))}
    </PanelSkeleton>
  );
}

/**
 * "Recent activity": the newest payments in a table (checkbox, payment, account, date, amount, status), with tabs
 * (All, Confirmed, To review, Moved), a search and a Filter link that opens Transactions. The row waiting for review is
 * highlighted. Under `@3xl` (the page container) the payments are a list; the table starts at `@3xl` and scrolls sideways inside its panel if it must.
 */
export function ActivityCard({ categories, accounts, today }: { categories: Map<string, Category>; accounts: Map<string, Account>; today: string }) {
  const query = useInfiniteQuery(transactionsQuery({}, ROWS));
  const timeZone = useQuery(settingsQuery).data?.timezone;
  const { reviewCount } = useShell();
  const [tab, setTab] = useState<ActivityTab>("all");
  const [text, setText] = useState("");
    return (
    <PanelState query={query} what="load your recent activity" skeleton={<ActivitySkeleton />}>
      {(data) => {
        const all = data.pages[0]?.items ?? [];
        const rows = filterActivity(all, tab, text, (t) => [t.payee, t.note, categories.get(t.categoryId ?? "")?.name, accounts.get(t.accountId)?.name, t.type === "transfer" ? accounts.get(t.toAccountId ?? "")?.name : null]);
        return (
          <Panel as="article" aria-labelledby="home-activity" className="@5xl:col-span-1">
            <Tabs value={tab} onValueChange={(v) => setTab(v as ActivityTab)} className="gap-0">
              <div className="flex flex-wrap items-center gap-2.5">
                <PanelHeader id="home-activity" title="Recent activity" />
                <TabsList aria-label="Show" className="h-auto gap-0.5 bg-well p-[0.1875rem] ring-1 ring-line2">
                  {ACTIVITY_TABS.map((value) => (
                    <TabsTrigger key={value} value={value} className="h-auto flex-none px-3 py-1.5 text-caption2 font-bold data-active:bg-card2 data-active:text-ink">
                      {ACTIVITY_TAB_LABELS[value]}
                    </TabsTrigger>
                  ))}
                </TabsList>
                <span className="ml-auto" />
                <label className="flex h-9 items-center gap-1.5 rounded-control bg-well px-2.5 ring-1 ring-line2 focus-within:ring-3 focus-within:ring-ring/40 pointer-coarse:h-11">
                  <Search className="size-3.5 text-ink3" aria-hidden="true" />
                  <span className="sr-only">Search activity</span>
                  <input value={text} onChange={(e) => setText(e.target.value)} placeholder="Search" className="w-24 bg-transparent text-caption2 outline-none placeholder:text-ink3" />
                </label>
                <Link to="/transactions" className="inline-flex h-9 items-center gap-1.5 rounded-control bg-well px-3 text-caption2 font-bold text-ink ring-1 ring-line2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40 pointer-coarse:h-11">
                  <SlidersHorizontal className="size-3.5" aria-hidden="true" />
                  Filter
                </Link>
              </div>
              <TabsContent value={tab} className="mt-3">
                {all.length === 0 ? (
                  <EmptyState layout="inline" icon={ArrowDownUp} title="No transactions yet" body="Your latest payments show here." />
                ) : (
                  <>
                    <ul className="@3xl:hidden">
                      {rows.map((t) => (
                        <ActivityListItem key={t.id} t={t} category={categories.get(t.categoryId ?? "")} accounts={accounts} today={today} />
                      ))}
                    </ul>
                    <div className="hidden min-w-0 @3xl:block">
                  <Table className="min-w-[40rem] border-separate border-spacing-0 text-footnote">
                    <TableHeader className="border-0">
                      <TableRow className="border-0 hover:bg-transparent">
                        <TableHead className={`${HEAD} pl-3`}>Payment</TableHead>
                        <TableHead className={HEAD}>Account</TableHead>
                        <TableHead className={HEAD}>Date</TableHead>
                        <TableHead className={HEAD}>Amount</TableHead>
                        <TableHead className={HEAD}>Status</TableHead>
                        <TableHead className={`${HEAD} w-0`}>
                          <span className="sr-only">Open</span>
                        </TableHead>
                      </TableRow>
                    </TableHeader>
                    <TableBody>
                      {rows.map((t) => (
                        <ActivityRow key={t.id} t={t} category={categories.get(t.categoryId ?? "")} accounts={accounts} today={today} timeZone={timeZone} />
                      ))}
                    </TableBody>
                  </Table>
                    </div>
                  </>
                )}
                {all.length > 0 && rows.length === 0 ? <NoRows tab={tab} searching={text.trim() !== ""} reviewCount={reviewCount} /> : null}
              </TabsContent>
            </Tabs>
          </Panel>
        );
      }}
    </PanelState>
  );
}
