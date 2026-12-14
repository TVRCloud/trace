import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import type { Transaction } from "@trace/shared/transactions";
import { ChevronRight } from "lucide-react";
import type { ReactNode } from "react";
import { AccountIcon } from "@/components/brand/account-icon";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { accountDigits, accountInstitution, accountSpokenLabel } from "@/utils/account-picker";
import { type AccountsLoad, missingAccountText } from "../utils/account-load";
import { ACCOUNT_LABEL, accountLine, sourceRow } from "../utils/transaction-view";

const ROW = "flex min-h-12 w-full items-center gap-3 py-2 pr-3 pl-4 text-left text-body-sm";
const TAPPABLE = "outline-none transition-colors hover:bg-[color-mix(in_oklch,var(--t-card2),var(--t-ink)_5%)] focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * The one grouped list under the hero: Category (not for a transfer), the account (From and To for a transfer), Note
 * and where it came from. Each row says its fact once. Category and Note open the form in place; an account opens
 * its page; the source row is only read.
 */
export function ReceiptDetails({
  transaction: t,
  category,
  accounts,
  accountsLoad,
  source,
  onEdit,
}: {
  transaction: Transaction;
  category?: Category;
  accounts: Map<string, Account>;
  /** Whether the accounts list loaded: a missing account is "deleted" only when it did. */
  accountsLoad: AccountsLoad;
  /** The bank's short name for "SMS · HDFC", when the account has one. */
  source: string | null;
  onEdit: () => void;
}) {
  const transfer = t.type === "transfer";
  const from = sourceRow(t.source, source);
  const categoryName = category?.name ?? "Other";
  return (
    <ul className="divide-y divide-line2 overflow-hidden rounded-lg bg-card2 [&>li]:min-w-0">
      {transfer ? null : (
        <li>
          <button type="button" className={`${ROW} ${TAPPABLE}`} onClick={onEdit} aria-label={`Category, ${categoryName}. Change`}>
            <Label>Category</Label>
            <span className="flex min-w-0 flex-1 items-center gap-2">
              <span aria-hidden="true" className="size-2 shrink-0 rounded-full" style={{ backgroundColor: `var(--t-row-${category?.color ?? "graphite"})` }} />
              <span className="truncate text-ink">{categoryName}</span>
            </span>
            <Chevron />
          </button>
        </li>
      )}
      <li>
        <AccountRow label={ACCOUNT_LABEL[t.type]} account={accounts.get(t.accountId)} load={accountsLoad} />
      </li>
      {transfer ? (
        <li>
          <AccountRow label="To" account={accounts.get(t.toAccountId ?? "")} load={accountsLoad} />
        </li>
      ) : null}
      <li>
        <button type="button" className={`${ROW} ${TAPPABLE}`} onClick={onEdit} aria-label={t.note ? `Note, ${t.note}. Change` : "Note. Add"}>
          <Label>Note</Label>
          <span className="min-w-0 flex-1">
            {t.note ? <span className="line-clamp-2 break-words whitespace-pre-wrap text-ink">{t.note}</span> : <span className="text-link">Add</span>}
          </span>
          <Chevron />
        </button>
      </li>
      <li className={ROW}>
        <Label>{from.label}</Label>
        <span className="min-w-0 flex-1 truncate text-ink">{from.value}</span>
      </li>
    </ul>
  );
}

function Label({ children }: { children: ReactNode }) {
  return <span className="w-[5.25rem] shrink-0 text-ink2">{children}</span>;
}

function Chevron() {
  return <ChevronRight className="size-4 shrink-0 text-ink3" aria-hidden="true" />;
}

function AccountRow({ label, account, load }: { label: string; account?: Account; load: AccountsLoad }) {
  if (!account) {
    // Deleted since (its transfers stay) only when the list loaded without it; no link to a page that isn't there.
    return (
      <div className={`${ROW} text-ink2`}>
        <Label>{label}</Label>
        {load === "loading" ? <SkeletonText>{missingAccountText(load)}</SkeletonText> : <span>{missingAccountText(load)}</span>}
      </div>
    );
  }
  return (
    <Link
      to="/accounts/$accountId"
      params={{ accountId: account.id }}
      aria-label={`${label}, ${accountSpokenLabel(account)}. Open account`}
      className={`${ROW} ${TAPPABLE}`}
    >
      <Label>{label}</Label>
      <span className="flex min-w-0 flex-1 items-center gap-2">
        <AccountIcon account={account} size="sm" className="size-6 [&_svg]:size-3.5" />
        <span className="truncate text-ink">{accountLine(account, accountInstitution(account)?.short, accountDigits(account))}</span>
      </span>
      <Chevron />
    </Link>
  );
}
