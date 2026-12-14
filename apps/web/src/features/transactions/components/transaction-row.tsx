import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import type { Transaction } from "@trace/shared/transactions";
import { CategoryToken } from "@/components/brand/category-token";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { rowMeta, signedFigure } from "../utils/transaction-view";

/** Title (old LedgerRow): what it was for, else the category, else "Transfer". */
export function transactionTitle(t: Transaction, category?: Category): string {
  return t.payee || (t.type === "transfer" ? "Transfer" : (category?.name ?? "Other"));
}

/**
 * One transaction: category token, title, "Category · account · source", and the signed amount (income in the
 * income colour; transfers have no sign). The whole row opens it; the open one carries an ember edge.
 */
export function TransactionRow({
  transaction: t,
  category,
  accounts,
  selected = false,
  sending = false,
  onOpen,
}: {
  transaction: Transaction;
  category?: Category;
  accounts: Map<string, Account>;
  /** The row open in the side panel. */
  selected?: boolean;
  /** An edit of this row waits for the connection (issue #56). */
  sending?: boolean;
  onOpen: () => void;
}) {
  const { mask } = useHideBalance();
  const meta = rowMeta(t, { category: category?.name, account: accounts.get(t.accountId)?.name ?? "Account", toAccount: accounts.get(t.toAccountId ?? "")?.name });
  return (
    <li>
      <button
        type="button"
        onClick={onOpen}
        aria-current={selected ? "true" : undefined}
        className={cn(
          "-mx-3 grid min-h-15 w-[calc(100%+1.5rem)] grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-x-3.5 rounded-md px-3 py-2.5 text-left outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40",
          selected && "bg-card2 shadow-[inset_0.1875rem_0_0_var(--t-link)]",
        )}
      >
        <CategoryToken category={category} transfer={t.type === "transfer"} className="size-9" />
        <span className="min-w-0">
          <span className="block truncate text-subhead">{transactionTitle(t, category)}</span>
          <span className="block truncate text-footnote text-ink2">{sending ? `Sending… · ${meta}` : meta}</span>
        </span>
        <span className={cn("tabular shrink-0 text-subhead", t.type === "income" ? "text-income" : "text-ink")}>{mask(signedFigure(t))}</span>
      </button>
    </li>
  );
}
