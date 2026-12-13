import { Link } from "@tanstack/react-router";
import type { Account } from "@trace/shared/accounts";
import type { Transaction } from "@trace/shared/transactions";
import { ChevronRight } from "lucide-react";
import { AccountIdentity } from "@/components/pickers/account-identity";
import { accountSpokenLabel } from "@/utils/account-picker";

const CAPTION = { expense: "Paid from", income: "Received in", transfer: "Moved between" } as const;

/**
 * The account(s) the money touched, each as the shared account identity ("HDFC · •• 4321" and its balance, a card's
 * as "₹22,601 owed"), linking to the account. A transfer shows From and To, one under the other.
 */
export function ReceiptAccounts({ transaction: t, accounts }: { transaction: Transaction; accounts: Map<string, Account> }) {
  const sides = t.type === "transfer" ? [{ lead: "From", id: t.accountId }, { lead: "To", id: t.toAccountId ?? "" }] : [{ lead: null, id: t.accountId }];
  return (
    <section aria-labelledby="receipt-accounts">
      <h3 id="receipt-accounts" className="mb-2 font-sans text-footnote text-ink2">
        {CAPTION[t.type]}
      </h3>
      <ul className="divide-y divide-line2 rounded-lg bg-card2">
        {sides.map(({ lead, id }) => (
          <li key={lead ?? "account"}>
            <AccountRow lead={lead} account={accounts.get(id)} />
          </li>
        ))}
      </ul>
    </section>
  );
}

function AccountRow({ lead, account }: { lead: string | null; account?: Account }) {
  const leadLabel = lead ? <span className="w-8 shrink-0 text-footnote text-ink2">{lead}</span> : null;
  if (!account) {
    // Deleted since (its transfers stay) or not loaded yet: say so, no link to a page that isn't there.
    return (
      <div className="flex min-h-15 items-center gap-3 px-3.5 py-2.5 text-body-sm text-ink2">
        {leadLabel}
        An account that was deleted
      </div>
    );
  }
  return (
    <Link
      to="/accounts/$accountId"
      params={{ accountId: account.id }}
      aria-label={`${lead ? `${lead} ` : ""}${accountSpokenLabel(account)}. Open account`}
      className="flex min-h-15 items-center gap-3 rounded-lg px-3.5 py-2.5 outline-none transition-colors hover:bg-[color-mix(in_oklch,var(--t-card2),var(--t-ink)_5%)] focus-visible:ring-3 focus-visible:ring-ring/40"
    >
      {leadLabel}
      <AccountIdentity account={account} />
      <ChevronRight className="size-4.5 shrink-0 text-ink3" aria-hidden="true" />
    </Link>
  );
}
