import { useQuery } from "@tanstack/react-query";
import { type Account, accountOwes, cardsOwedTotal } from "@trace/shared/accounts";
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
import { useWide } from "@/hooks/use-wide";
import { AccountDialog } from "./account-dialog";
import { AccountForm, accountTitle } from "./account-form";
import { creditLines } from "@trace/shared/accounts";
import { AccountSection } from "./account-section";
import { AccountStats } from "./account-stats";
import { AccountsSkeleton } from "./accounts-skeleton";
import { ArchivedSection } from "./archived-section";
import { ConfirmDialog } from "./confirm-dialog";
import { NetWorthHero } from "./net-worth-hero";

type Filter = "all" | "cards" | "banks";
const ownTotal = (list: Account[]) => list.reduce((s, a) => s + a.balance, 0);

/**
 * Accounts (old app's Accounts tab, laid out for the browser): net worth hero
 * and totals on the left, then "Money you have" (grouped by type, never by balance), "Cards and loans" and
 * archived accounts. Filter by cards or banks, drag to reorder.
 */
export function AccountsPage() {
  const query = useQuery(accountsQuery);
  const all = query.data ?? [];
  const controls = useAccountControls(all);
  const [filter, setFilter] = useState<Filter>("all");
  // On a wide window the form takes the place of the net worth card (it has no room beside the lists); otherwise a dialog.
  const wide = useWide();

  const live = all.filter((a) => a.archivedAt === null);
  const panelShown = wide && query.isSuccess && live.length > 0;
  const panel = panelShown ? controls.dialog : null;
  const shown = live.filter((a) => (filter === "cards" ? a.type === "credit_card" : filter === "banks" ? a.type !== "credit_card" : true));
  const own = shown.filter((a) => !accountOwes(a));
  const owe = shown.filter((a) => accountOwes(a));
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
            <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]">
              {/* The panel is a direct grid child and sticks on its own (no second sticky wrapper around it). */}
              {panel ? (
                <DetailPanel title={accountTitle(panel)} description="Name the account, pick its type and colour, and add its balance." onClose={controls.closeDialog} gate={controls.gate} itemKey={panel.mode === "edit" ? panel.account.id : `new:${panel.type}`}>
                  <AccountForm state={panel} onClose={controls.closeDialog} onArchive={controls.askArchive} onDelete={controls.askDelete} onDirtyChange={controls.gate.setUnsaved} />
                </DetailPanel>
              ) : (
                <div className="flex flex-col gap-4 lg:sticky lg:top-6">
                  <NetWorthHero worth={worth} />
                  <AccountStats worth={worth} accounts={all} />
                  {lines.size ? (
                    <Button asChild variant="secondary">
                      <Link to="/accounts/cards">
                        <CreditCard /> Credit cards: dues and limits
                      </Link>
                    </Button>
                  ) : null}
                </div>
              )}
              <div className="flex flex-col gap-4">
                <Tabs value={filter} onValueChange={(v) => setFilter(v as Filter)}>
                  <TabsList aria-label="Show">
                    <TabsTrigger value="all">All</TabsTrigger>
                    <TabsTrigger value="cards">Credit cards</TabsTrigger>
                    <TabsTrigger value="banks">Banks and more</TabsTrigger>
                  </TabsList>
                </Tabs>
                {pending}
                {filter !== "cards" || own.length ? (
                  <AccountSection
                    title="Money you have"
                    totalText={formatMoney(ownTotal(own), { whole: true })}
                    accounts={own}
                    actions={controls.rowActions}
                    addLabel="Add an account"
                    onAdd={() => controls.add("bank")}
                    onReorder={controls.reorderGroup}
                    lines={lines}
                  />
                ) : null}
                {filter !== "banks" || owe.length ? (
                  <AccountSection
                    title="Cards and loans"
                    totalText={`${formatMoney(cardsOwedTotal(owe), { whole: true })} owed`}
                    accounts={owe}
                    actions={controls.rowActions}
                    addLabel="Add a card or loan"
                    onAdd={() => controls.add("credit_card")}
                    onReorder={controls.reorderGroup}
                    lines={lines}
                  />
                ) : null}
                <ArchivedSection accounts={all.filter((a) => a.archivedAt !== null)} actions={controls.rowActions} />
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
