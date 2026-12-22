import type { Account } from "@trace/shared/accounts";
import { type Category, pickable } from "@trace/shared/categories";
import { currencySymbol, formatMoney, parseAmount } from "@trace/shared/money";
import { type TransactionFormErrors, emptyTransactionForm } from "@trace/shared/transaction-form";
import { ArrowRight, ChevronRight, Plus, Tags } from "lucide-react";
import { useRef, useState } from "react";
import { toast } from "sonner";
import { CATEGORY_ICON_COMPONENTS } from "@/components/brand/category-token";
import { EmptyState } from "@/components/feedback/empty-state";
import { InlineMessage } from "@/components/feedback/inline-message";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { useShell } from "@/components/layout/shell-context";
import { Panel, PanelHeader } from "@/components/layout/panel";
import { PanelSkeleton, PanelState, TitleBone } from "@/components/layout/panel-state";
import { AccountPicker } from "@/components/pickers/account-picker";
import { Button } from "@/components/ui/button";
import { EMBER_BUTTON } from "@/components/ui/ember-button";
import { Skeleton } from "@/components/ui/skeleton";
import { Spinner } from "@/components/ui/spinner";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useLastAccount } from "@/hooks/use-last-account";
import { useToday } from "@/hooks/use-today";
import { useTransactionSave } from "@/hooks/use-transaction-save";
import { cn } from "@/lib/utils";
import { quickAddDefaults } from "../utils/quick-add";

const SHOWN = 4;

type CategoriesQuery = Parameters<typeof PanelState<Category[]>>[0]["query"];

function QuickAddSkeleton() {
  return (
    <PanelSkeleton label="Loading quick add">
      <TitleBone className="w-[35%]" />
      <div className="flex justify-between gap-1.5">
        {[0, 1, 2, 3, 4].map((i) => (
          <Skeleton key={i} className="size-[2.875rem] rounded-full" />
        ))}
      </div>
      <Skeleton className="h-[4.5rem] rounded-well" />
      <Skeleton className="mt-auto h-12 rounded-control" />
    </PanelSkeleton>
  );
}

/** Quick add waits for the categories (a skeleton, or its own error with Retry), and with no spending category offers to make one. */
export function QuickAddCard({ categories, accounts }: { categories: CategoriesQuery; accounts: Account[] }) {
  return (
    <PanelState query={categories} what="load your categories" skeleton={<QuickAddSkeleton />}>
      {(list) =>
        pickable(list, "expense").length === 0 ? (
          <Panel as="article" aria-labelledby="home-quick-add">
            <PanelHeader id="home-quick-add" title="Quick add" />
            <div className="mt-4">
              <EmptyState layout="inline" icon={Tags} title="No spending categories" body="Add one to log a payment from here." action={<TextLink to="/categories">Open categories</TextLink>} />
            </div>
          </Panel>
        ) : (
          <QuickAddForm categories={list} accounts={accounts} />
        )
      }
    </PanelState>
  );
}

/**
 * "Quick add": pick a category, type an amount, choose the account and add an expense without opening New entry. It saves
 * through the same hook as New entry (`useTransactionSave`: the same validation, the same id kept for a retry, the same
 * "Save when connection is back"). "Add" and "All categories" open the full New entry.
 */
function QuickAddForm({ categories, accounts }: { categories: readonly Category[]; accounts: Account[] }) {
  const { openNewEntry } = useShell();
  const today = useToday();
  const last = useLastAccount();
  const { mask } = useHideBalance();
  const list = pickable(categories, "expense");
  const { categoryId: firstCategory, accountId: firstAccount } = quickAddDefaults(list, accounts, last.read());
  const [picked, setPicked] = useState<string | null>(null);
  const [account, setAccount] = useState<string | null>(null);
  const [amount, setAmount] = useState("");
  const [errors, setErrors] = useState<TransactionFormErrors>({});
  const categoryId = picked && list.some((c) => c.id === picked) ? picked : firstCategory;
  const accountId = account && accounts.some((a) => a.id === account) ? account : firstAccount;
  const category = list.find((c) => c.id === categoryId);
  const cents = parseAmount(amount) ?? 0;
  const values = { ...emptyTransactionForm(accountId, today), type: "expense" as const, amount, categoryId, accountId };
  // A save that waits for the connection already said so ("Save when connection is back"): "Added" only follows a real save.
  const queued = useRef(false);
  const tx = useTransactionSave({
    onSaved: () => {
      if (!queued.current) toast(`Added ${mask(formatMoney(cents, { whole: cents % 100 === 0 }))} to ${category?.name ?? "Other"}`);
      queued.current = false;
      setAmount("");
      setErrors({});
    },
  });

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    if (tx.pending) return;
    const found = await tx.save(values);
    if (found) setErrors(found);
    else {
      last.write(accountId);
    }
  }

  return (
    <Panel as="article" aria-labelledby="home-quick-add" className="flex flex-col @3xl:col-span-2 @min-[60rem]:col-span-1">
      <PanelHeader id="home-quick-add" title="Quick add" action={<TextLink to="/categories" size="footnote" className="font-semibold">All categories <ChevronRight aria-hidden="true" /></TextLink>} />
      <form onSubmit={submit} noValidate className="flex flex-1 flex-col">
        <div className="mt-4.5 flex justify-between gap-1.5">
          <button type="button" onClick={() => openNewEntry()} aria-label="Add: open New entry" className="flex flex-col items-center gap-1.5 rounded-sm text-caption2 font-semibold text-ink3 outline-none hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40">
            <span aria-hidden="true" className="grid size-[2.875rem] place-items-center rounded-full border-[1.5px] border-dashed border-line">
              <Plus className="size-5" />
            </span>
            Add
          </button>
          <div role="radiogroup" aria-label="Category" className="contents">
          {list.slice(0, SHOWN).map((c) => {
            const Icon = CATEGORY_ICON_COMPONENTS[c.icon];
            const on = c.id === categoryId;
            return (
              <button
                key={c.id}
                type="button"
                role="radio"
                aria-checked={on}
                onClick={() => {
                  setPicked(c.id);
                  setErrors((e) => ({ ...e, categoryId: undefined }));
                }}
                className={cn("flex min-w-0 flex-col items-center gap-1.5 rounded-sm text-caption2 outline-none focus-visible:ring-3 focus-visible:ring-ring/40", on ? "font-bold text-ink" : "font-semibold text-ink3 hover:text-ink")}
              >
                <span
                  aria-hidden="true"
                  className={cn("grid size-[2.875rem] place-items-center rounded-full", on ? "bg-gradient-to-br from-ember-start to-hero text-on-hero ring-2 ring-hero ring-offset-[0.1875rem] ring-offset-card" : "bg-card2 text-ink2")}
                >
                  <Icon className="size-5" strokeWidth={2} />
                </span>
                <span className="max-w-full truncate">{c.name}</span>
              </button>
            );
          })}
          </div>
        </div>
        <div className="mt-4.5 flex flex-wrap items-center justify-between gap-2.5 rounded-well bg-well px-3.5 py-3 ring-1 ring-line2">
          <div className="min-w-0">
            <label htmlFor="quick-amount" className="block text-caption2 font-semibold text-ink2">
              Amount
            </label>
            <div className="flex items-baseline gap-0.5 font-display text-title2 font-extrabold text-ink">
              <span aria-hidden="true">{currencySymbol()}</span>
              <input
                id="quick-amount"
                inputMode="decimal"
                autoComplete="off"
                placeholder="0"
                value={amount}
                aria-invalid={!!errors.amount}
                onChange={(e) => {
                  setAmount(e.target.value.replace(/[^\d.]/g, ""));
                  setErrors((x) => ({ ...x, amount: undefined, form: undefined }));
                }}
                style={{ width: `${Math.max(amount.length, 1) + 1}ch` }}
                className="tabular min-w-0 max-w-full bg-transparent p-0 font-display text-title2 font-extrabold outline-none placeholder:text-ink3 focus-visible:ring-0"
              />
            </div>
          </div>
          <div className="min-w-0">
            <AccountPicker label="Account" accounts={accounts} value={accountId} onChange={setAccount} variant="pill" />
          </div>
        </div>
        {[errors.amount, errors.categoryId, errors.accountId, errors.form].filter(Boolean).map((m) => (
          <InlineMessage key={m} warn message={m} className="mt-3" />
        ))}
        <div className="mt-3 empty:hidden">
          <SaveProblem error={tx.error} action="save the transaction" onQueue={() => {
              queued.current = true;
              tx.queue(`${mask(formatMoney(cents))} · ${category?.name ?? "Other"}`, values);
            }} onRetry={() => void tx.save(values)} />
        </div>
        <Button type="submit" variant="ghost" disabled={tx.pending} className={cn(EMBER_BUTTON, "mt-auto justify-center py-3.5")}>
          {tx.pending ? <Spinner /> : null}
          {cents ? `Add ${mask(formatMoney(cents, { whole: cents % 100 === 0 }))} to ${category?.name ?? "Other"}` : `Add to ${category?.name ?? "Other"}`}
          <ArrowRight aria-hidden="true" />
        </Button>
        <PendingHint pending={tx.pending} />
      </form>
    </Panel>
  );
}
