import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { formatMoney } from "@trace/shared/money";
import type { Transaction } from "@trace/shared/transactions";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";

/** Title (old LedgerRow): what it was for, else the category, else "Transfer". */
export function transactionTitle(t: Transaction, category?: Category): string {
  return t.payee || (t.type === "transfer" ? "Transfer" : (category?.name ?? "Other"));
}

/**
 * One transaction (old LedgerRow): category token, title, "Paid · account" /
 * "Received · account" / "From to To", and the signed amount (transfers have
 * no sign).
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
  const from = accounts.get(t.accountId)?.name ?? "Account";
  const subtitle =
    t.type === "transfer" ? `${from} to ${accounts.get(t.toAccountId ?? "")?.name ?? "Account"}` : `${t.type === "expense" ? "Paid" : "Received"} · ${from}`;
  const amount = `${t.type === "expense" ? "−" : t.type === "income" ? "+" : ""}${formatMoney(t.amount)}`;
  return (
    <li>
      <button
        type="button"
        onClick={onOpen}
        aria-current={selected ? "true" : undefined}
        className={cn("flex min-h-15 w-full items-center gap-3 rounded-lg px-3 py-2 text-left outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40", selected && "bg-card2")}
      >
        <CategoryToken category={category} transfer={t.type === "transfer"} />
        <span className="min-w-0 flex-1">
          <span className="block truncate text-body font-medium">{transactionTitle(t, category)}</span>
          <span className="block truncate text-footnote text-ink2">{sending ? `Sending… · ${subtitle}` : subtitle}</span>
        </span>
        <span className={cn("tabular shrink-0 text-headline", t.type === "income" ? "text-income" : "text-ink")}>{amount}</span>
      </button>
    </li>
  );
}
