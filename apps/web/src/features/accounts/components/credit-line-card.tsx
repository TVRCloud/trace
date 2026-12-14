import { type CreditLine } from "@trace/shared/accounts";
import { CardTile } from "./card-tile";
import { CardUsageBar } from "./card-usage-bar";

/**
 * One credit limit: its cards as rows (face beside details), and the limit's use once (cards that share a limit are
 * not counted twice). A card with a limit to itself shows the use inside its row; cards that share one show it under
 * the rows.
 */
export function CreditLineCard({ line, today }: { line: CreditLine; today: string }) {
  const usage = line.limit ? (
    <CardUsageBar balance={-line.used} limit={line.limit} across={line.shared ? line.cards.length : 1} />
  ) : (
    <p className="text-footnote text-link">Add the limit on the account to see how much is used.</p>
  );
  return (
    <section aria-label={line.shared ? `Cards sharing a limit: ${line.cards.map((c) => c.name).join(", ")}` : line.cards[0]?.name} className="flex flex-col gap-4 rounded-lg bg-card p-5 ring-1 ring-line2">
      {line.shared ? <p className="text-subhead text-ink2">Shared limit across {line.cards.length} cards</p> : null}
      <ul className="flex flex-col gap-5">
        {line.cards.map((c) => (
          <CardTile key={c.id} account={c} today={today}>
            {line.shared ? null : usage}
          </CardTile>
        ))}
      </ul>
      {line.shared ? <div className="border-t border-line2 pt-4">{usage}</div> : null}
    </section>
  );
}
