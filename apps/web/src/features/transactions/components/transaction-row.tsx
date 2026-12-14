import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { signedAmount } from "@trace/shared/money-display";
import type { Transaction } from "@trace/shared/transactions";
import { CategoryToken } from "@/components/brand/category-token";
import { ListRow } from "@/components/layout/list-row";
import { transactionTitle } from "@/utils/transaction-title";
import { rowCellsDense, rowMeta } from "../utils/transaction-view";

/**
 * One transaction: category token, title, "Category · account · source" (on a wide list two dense columns, the note in place of an empty source), and the signed amount (income in the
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
  const parts = { category: category?.name, account: accounts.get(t.accountId)?.name ?? "Account", toAccount: accounts.get(t.toAccountId ?? "")?.name };
  const meta = rowMeta(t, parts);
  return (
    <li>
      <ListRow
        leading={<CategoryToken category={category} transfer={t.type === "transfer"} className="size-10" />}
        title={transactionTitle(t, category)}
        subtitle={sending ? `Sending… · ${meta}` : meta}
        cells={rowCellsDense(t, parts, sending)}
        dense
        amount={{ text: signedAmount(t.type, t.amount), tone: t.type === "income" ? "income" : "ink" }}
        selected={selected}
        onClick={onOpen}
      />
    </li>
  );
}
