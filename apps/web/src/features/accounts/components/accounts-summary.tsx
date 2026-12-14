import { type Account, creditLines } from "@trace/shared/accounts";
import { formatMoney } from "@trace/shared/money";
import { type NetWorth } from "@trace/shared/net-worth";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { accountsFacts } from "../utils/accounts-summary";
import { dueIn } from "../utils/card-dates";
import { summaryColumns } from "../utils/summary-styles";
import { NetWorthHero } from "./net-worth-hero";
import { SummaryTile } from "./summary-tile";
import { cn } from "@/lib/utils";

const money = (p: number) => formatMoney(p, { whole: true });
const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The top: net worth as the wide card (range switch, trend, what it is made of), beside compact tiles for money you have, owed on cards and credit still available (per limit, ADR 0028). On a phone the tiles sit in one row under it. */
export function AccountsSummary({ worth, accounts }: { worth: NetWorth; accounts: Account[] }) {
  const { mask } = useHideBalance();
  const today = useToday();
  const facts = accountsFacts(accounts, today);
  const lines = creditLines(accounts).filter((l) => l.limit !== null);
  const available = lines.reduce((sum, l) => sum + l.available, 0);
  const owedNote = worth.owed <= 0 ? "Nothing owed" : facts.nextDueInDays !== null ? dueIn(facts.nextDueInDays) : `On ${plural(facts.cards, "card", "cards")}`;
  return (
    <div className="grid grid-cols-1 gap-4.5 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
      <NetWorthHero worth={worth} />
      <div className={cn("grid gap-2 sm:gap-4.5 lg:auto-rows-fr lg:grid-cols-1", summaryColumns(lines.length ? 3 : 2))}>
        <SummaryTile label="Money you have" value={mask(money(worth.own))} note={`Across ${plural(facts.moneyAccounts, "account", "accounts")}`} />
        <SummaryTile label="Owed on cards" value={mask(money(worth.owed))} tone={worth.owed > 0 ? "text-expense" : "text-ink"} note={owedNote} />
        {lines.length ? <SummaryTile label="Credit available" value={mask(money(available))} note={facts.limitUsedPercent !== null ? `${facts.limitUsedPercent}% of limit used` : undefined} /> : null}
      </div>
    </div>
  );
}
