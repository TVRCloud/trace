import { useQuery } from "@tanstack/react-query";
import { ACCOUNT_TYPES, type Account, type AccountType, cardsOwedTotal, creditLines } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { netWorthOf } from "@trace/shared/net-worth";
import { Link } from "@tanstack/react-router";
import { CreditCard, Plus, Wallet } from "lucide-react";
import { useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { readDraft } from "@/lib/drafts";
import type { AccountFormValues } from "@trace/shared/account-form";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { accountsQuery } from "@/lib/accounts";
import { useAccountControls } from "../hooks/use-account-controls";
import { DetailPanel } from "@/components/layout/detail-panel";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useWide } from "@/hooks/use-wide";
import { AccountDialog } from "./account-dialog";
import { AccountForm, accountTitle } from "./account-form";
import { AccountSection } from "./account-section";
import { AccountsSummary } from "./accounts-summary";
import { AccountsSkeleton } from "./accounts-skeleton";
import { ArchivedSection } from "./archived-section";
import { ConfirmDialog } from "./confirm-dialog";
import { FilteredEmpty } from "./filtered-empty";

type Filter = "all" | "cards" | "banks";
const ownTotal = (list: Account[]) => list.reduce((s, a) => s + a.balance, 0);
const GROUP_TITLES: Record<AccountType, string> = {
  bank: "Bank accounts",
  savings: "Savings",
  cash: "Cash",
  wallet: "Wallets",
  investment: "Investments",
  credit_card: "Credit cards",
};

/**
 * Accounts (direction B): a summary row (money you have, owed on cards, credit available, net worth with its trend), then
 * the accounts grouped by type in one panel, then archived ones. Filter by cards or banks, drag to reorder inside a
 * group. On a wide window the add/edit form opens beside the list.
 */
export function AccountsPage() {
  const query = useQuery(accountsQuery);
  const all = query.data ?? [];
  const controls = useAccountControls(all);
  const { mask } = useHideBalance();
  const [filter, setFilter] = useState<Filter>("all");
  // On a wide window the form opens beside the list; otherwise a dialog.
  const wide = useWide();

  const live = all.filter((a) => a.archivedAt === null);
  const panelShown = wide && query.isSuccess && live.length > 0;
  const panel = panelShown ? controls.dialog : null;
  const shown = live.filter((a) => (filter === "cards" ? a.type === "credit_card" : filter === "banks" ? a.type !== "credit_card" : true));
  const groups = ACCOUNT_TYPES.map((type) => ({ type, accounts: shown.filter((a) => a.type === type) })).filter((g) => g.accounts.length > 0);
  const worth = netWorthOf(all);
  const lines = new Map(creditLines(all).map((l) => [l.id, l]));
  // New accounts saved on this device, waiting for the connection (issue #56).
  const pending = <PendingWrites entries={usePendingWrites("account").creates} onFix={controls.fix} />;

  const addButton = (
    <Button onClick={() => controls.add()} aria-label="Add account">
      <Plus /> <span className="max-sm:sr-only">Add account</span>
    </Button>
  );

  return (
    <>
      <PageHeader title="Accounts" subtitle="Everything you own and owe, in one place." actions={addButton} />

      <UnsentDraftPrompt draftKey="account.new" what="account" open={!!controls.dialog} onRestore={() => controls.add(readDraft<AccountFormValues>("account.new")?.type ?? "bank")} />
      <QueryState query={query} what="load your accounts" skeleton={<AccountsSkeleton />}>
        {() =>
          live.length === 0 ? (
            <div className="flex flex-col gap-4">
              {pending}
              <EmptyState
                icon={Wallet}
                title="Your wallet is empty"
                body="No accounts yet. Add a bank account, cash or a card to see where your money is."
                action={<Button onClick={() => controls.add()}>Add account</Button>}
              />
              <ArchivedSection accounts={all.filter((a) => a.archivedAt !== null)} actions={controls.rowActions} startOpen />
            </div>
          ) : (
            <div className="flex flex-col gap-4.5">
              <AccountsSummary worth={worth} accounts={all} />
              {/* The panel is a direct grid child and sticks on its own (no second sticky wrapper around it). */}
              <div className={panel ? "grid grid-cols-1 items-start gap-4.5 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]" : "contents"}>
                <div className="flex min-w-0 flex-col gap-4.5">
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <Tabs value={filter} onValueChange={(v) => setFilter(v as Filter)}>
                      <TabsList aria-label="Show">
                        <TabsTrigger value="all">All</TabsTrigger>
                        <TabsTrigger value="cards">Credit cards</TabsTrigger>
                        <TabsTrigger value="banks">Banks and more</TabsTrigger>
                      </TabsList>
                    </Tabs>
                    {lines.size ? (
                      <Button asChild variant="secondary" size="sm">
                        <Link to="/accounts/cards">
                          <CreditCard /> Credit cards: dues and limits
                        </Link>
                      </Button>
                    ) : null}
                  </div>
                  {pending}
                  <div className="flex flex-col gap-5 rounded-lg bg-card p-3 ring-1 ring-line2">
                    {groups.map((g) => (
                      <AccountSection
                        key={g.type}
                        title={GROUP_TITLES[g.type]}
                        totalText={mask(g.type === "credit_card" ? `${formatMoney(cardsOwedTotal(g.accounts), { whole: true })} owed` : formatMoney(ownTotal(g.accounts), { whole: true }))}
                        accounts={g.accounts}
                        actions={controls.rowActions}
                        onReorder={controls.reorderGroup}
                        lines={lines}
                      />
                    ))}
                    {groups.length === 0 && filter !== "all" ? <FilteredEmpty filter={filter} onAddCard={() => controls.add("credit_card")} onAddAccount={() => controls.add("bank")} onShowAll={() => setFilter("all")} /> : null}
                    <div className="flex flex-wrap gap-x-5 border-t border-line2 px-3 pt-3">
                      <button type="button" onClick={() => controls.add("bank")} className="flex min-h-11 items-center gap-1.5 rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
                        <Plus className="size-4" aria-hidden="true" /> Add an account
                      </button>
                      <button type="button" onClick={() => controls.add("credit_card")} className="flex min-h-11 items-center gap-1.5 rounded-sm text-subhead text-link outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/40">
                        <Plus className="size-4" aria-hidden="true" /> Add a card
                      </button>
                    </div>
                  </div>
                  <ArchivedSection accounts={all.filter((a) => a.archivedAt !== null)} actions={controls.rowActions} />
                </div>
                {panel ? (
                  <DetailPanel title={accountTitle(panel)} description="Name the account, pick its type and colour, and add its balance." onClose={controls.closeDialog} gate={controls.gate} itemKey={panel.mode === "edit" ? panel.account.id : `new:${panel.type}`}>
                    <AccountForm state={panel} onClose={controls.closeDialog} onArchive={controls.askArchive} onDelete={controls.askDelete} onDirtyChange={controls.gate.setUnsaved} />
                  </DetailPanel>
                ) : null}
              </div>
            </div>
          )
        }
      </QueryState>

      <AccountDialog state={wide && panelShown ? null : controls.dialog} onClose={controls.closeDialog} onArchive={controls.askArchive} onDelete={controls.askDelete} gate={controls.gate} />
      <ConfirmDialog confirm={controls.confirm} onClose={controls.closeConfirm} />
    </>
  );
}
