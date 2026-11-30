import type { Account, NetWorth } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";

/** The old web page's stat tiles: what you own, what you owe, and credit still available on cards. */
export function AccountStats({ worth, accounts }: { worth: NetWorth; accounts: Account[] }) {
  const cards = accounts.filter((a) => a.archivedAt === null && a.type === "credit_card" && a.card?.creditLimit);
  const available = cards.reduce((sum, a) => sum + Math.max(0, (a.card?.creditLimit ?? 0) + Math.min(0, a.balance)), 0);
  const tiles = [
    { label: "What you own", value: worth.own, tone: "text-ink" },
    { label: "What you owe", value: worth.owed, tone: worth.owed > 0 ? "text-expense" : "text-ink" },
    ...(cards.length ? [{ label: "Credit available", value: available, tone: "text-ink" }] : []),
  ];
  return (
    <dl className="grid grid-cols-2 gap-3 [&>*:last-child:nth-child(odd)]:col-span-2">
      {tiles.map((t) => (
        <div key={t.label} className="rounded-lg bg-card p-4 ring-1 ring-line2">
          <dt className="text-footnote text-ink2">{t.label}</dt>
          <dd className={`tabular mt-1 font-display text-title3 ${t.tone}`}>{formatMoney(t.value, { whole: true })}</dd>
        </div>
      ))}
    </dl>
  );
}
