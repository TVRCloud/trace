import { type Account, creditLines } from "@trace/shared/accounts";
import { type NetWorth } from "@trace/shared/net-worth";
import { formatMoney } from "@trace/shared/money";

/** The old web page's stat tiles: money you have, owed on cards, and credit still available on cards. */
export function AccountStats({ worth, accounts }: { worth: NetWorth; accounts: Account[] }) {
  // Per limit, not per card: two cards on one limit have one available amount (ADR 0028).
  const lines = creditLines(accounts).filter((l) => l.limit !== null);
  const available = lines.reduce((sum, l) => sum + l.available, 0);
  const tiles = [
    { label: "Money you have", value: worth.own, tone: "text-ink" },
    { label: "Owed on cards", value: worth.owed, tone: worth.owed > 0 ? "text-expense" : "text-ink" },
    ...(lines.length ? [{ label: "Credit available", value: available, tone: "text-ink" }] : []),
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
