import { type CreditLine } from "@trace/shared/accounts";
import { Card } from "@/components/layout/card";
import { CardTile } from "./card-tile";
import { CardUsageBar } from "./card-usage-bar";

/**
 * One credit limit: its cards as rows (face beside details), and the limit's use once (cards that share a limit are
 * not counted twice). A card with a limit to itself shows the use inside its row; cards that share one show it under
 * the rows.
 */
export function CreditLineCard({ line, today, canPay }: { line: CreditLine; today: string; canPay?: boolean }) {
  const usage = line.limit ? (
    <CardUsageBar balance={-line.used} limit={line.limit} across={line.shared ? line.cards.length : 1} />
  ) : (
    <p className="text-footnote text-ink2">Add the limit on the account to see how much is used.</p>
  );
  return (
    <Card aria-label={line.shared ? `Cards sharing a limit: ${line.cards.map((c) => c.name).join(", ")}` : line.cards[0]?.name} className="gap-4">
      {line.shared ? <p className="text-subhead text-ink2">Shared limit and bill across {line.cards.length} cards</p> : null}
      <ul className="flex flex-col gap-5">
        {line.cards.map((c) => (
          <CardTile key={c.id} account={c} today={today} line={line} canPay={canPay}>
            {line.shared ? null : usage}
          </CardTile>
        ))}
      </ul>
      {line.shared ? <div className="border-t border-line2 pt-4">{usage}</div> : null}
    </Card>
  );
}
