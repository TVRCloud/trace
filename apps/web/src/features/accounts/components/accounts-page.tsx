import { HeaderAction } from "@/components/layout/header-action";
import { useQuery } from "@tanstack/react-query";
import { ACCOUNT_TYPES, type Account, type AccountType, cardsOwedTotal, creditLines } from "@trace/shared/accounts";
import { formatShown, wholeOrSmall } from "@trace/shared/money";
import { netWorthOf } from "@trace/shared/net-worth";
import { Link, useNavigate } from "@tanstack/react-router";
import { CreditCard, Plus, Wallet } from "lucide-react";
import { useEffect, useState } from "react";
import { EmptyState } from "@/components/feedback/empty-state";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { readDraft } from "@/lib/drafts";
import type { AccountFormValues } from "@trace/shared/account-form";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { Card } from "@/components/layout/card";
import { PageHeader } from "@/components/layout/page-header";
import { Toolbar } from "@/components/layout/toolbar";
import { Button } from "@/components/ui/button";
import { TextLink } from "@/components/ui/text-link";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { accountsQuery } from "@/lib/accounts";
import { useAccountControls } from "../hooks/use-account-controls";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { AccountDialog } from "./account-dialog";
import { AccountSection } from "./account-section";
import { AccountsSummary } from "./accounts-summary";
import { AccountsSkeleton } from "./accounts-skeleton";
import { ArchivedSection } from "./archived-section";
import { ConfirmDialog } from "./confirm-dialog";
import { FilteredEmpty } from "./filtered-empty";

type Filter = "all" | "cards" | "banks";
// The sum of each account's shown figure (Android `wholeOrSmall`), so the group total adds up to its rows.
const ownTotal = (list: Account[]) => list.reduce((s, a) => s + wholeOrSmall(a.balance), 0);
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
 * group. The add/edit form opens in the detail sheet.
 */
export function AccountsPage({ add }: { add?: AccountType }) {
  const query = useQuery(accountsQuery);
  const all = query.data ?? [];
  const controls = useAccountControls(all);
  const { mask } = useHideBalance();
  const [filter, setFilter] = useState<Filter>("all");
  const navigate = useNavigate();
  // A link can open the add form (?add=); closing it drops the param, so the same link works again.
  useEffect(() => {
    if (add) controls.add(add);
  }, [add]);
  const closeDialog = () => {
    controls.closeDialog();
    if (add) void navigate({ to: "/accounts", search: {}, replace: true, resetScroll: false });
  };

  const live = all.filter((a) => a.archivedAt === null);
  const shown = live.filter((a) => (filter === "cards" ? a.type === "credit_card" : filter === "banks" ? a.type !== "credit_card" : true));
  const groups = ACCOUNT_TYPES.map((type) => ({ type, accounts: shown.filter((a) => a.type === type) })).filter((g) => g.accounts.length > 0);
  const worth = netWorthOf(all);
  const lines = new Map(creditLines(all).map((l) => [l.id, l]));
  // New accounts saved on this device, waiting for the connection (issue #56).
  const pending = <PendingWrites entries={usePendingWrites("account").creates} onFix={controls.fix} />;

  return (
    <>
      <PageHeader money title="Accounts" subtitle="Everything you own and owe, in one place." compact={<HeaderAction icon={<Plus />} label="Add account" onClick={() => controls.add()} />} />

      <UnsentDraftPrompt draftKey="account.new" what="account" open={!!controls.dialog} onRestore={() => controls.add(readDraft<AccountFormValues>("account.new")?.type ?? "bank")} />
      <QueryState query={query} what="load your accounts" skeleton={<AccountsSkeleton />}>
        {() =>
          live.length === 0 ? (
            <div className="flex flex-col gap-4.5">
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
              <Toolbar aria-label="Filter accounts" className="justify-between">
                <Tabs value={filter} onValueChange={(v) => setFilter(v as Filter)}>
                  <TabsList aria-label="Show">
                    <TabsTrigger value="all">All</TabsTrigger>
                    <TabsTrigger value="cards">Credit cards</TabsTrigger>
                    <TabsTrigger value="banks">Banks and more</TabsTrigger>
                  </TabsList>
                </Tabs>
                {lines.size ? (
                  <Button asChild variant="secondary">
                    <Link to="/accounts/cards">
                      <CreditCard /> Credit cards: dues and limits
                    </Link>
                  </Button>
                ) : null}
              </Toolbar>
              {pending}
              <Card padding="list">
                {groups.map((g) => (
                  <AccountSection
                    key={g.type}
                    id={g.type}
                    title={GROUP_TITLES[g.type]}
                    totalText={mask(g.type === "credit_card" ? `${formatShown(cardsOwedTotal(g.accounts))} owed` : formatShown(ownTotal(g.accounts)))}
                    accounts={g.accounts}
                    actions={controls.rowActions}
                    onReorder={controls.reorderGroup}
                    lines={lines}
                  />
                ))}
                {groups.length === 0 && filter !== "all" ? <FilteredEmpty filter={filter} onAddCard={() => controls.add("credit_card")} onAddAccount={() => controls.add("bank")} onShowAll={() => setFilter("all")} /> : null}
                <div className="mt-2 flex flex-wrap gap-x-5 border-t border-line2 px-3 pt-3">
                  <TextLink onClick={() => controls.add("bank")} icon={<Plus aria-hidden="true" />} className="min-h-11">
                    Add an account
                  </TextLink>
                  <TextLink onClick={() => controls.add("credit_card")} icon={<Plus aria-hidden="true" />} className="min-h-11">
                    Add a card
                  </TextLink>
                </div>
              </Card>
              <ArchivedSection accounts={all.filter((a) => a.archivedAt !== null)} actions={controls.rowActions} />
            </div>
          )
        }
      </QueryState>

      <AccountDialog state={controls.dialog} onClose={closeDialog} onArchive={controls.askArchive} onDelete={controls.askDelete} gate={controls.gate} />
      <ConfirmDialog confirm={controls.confirm} onClose={controls.closeConfirm} />
    </>
  );
}
