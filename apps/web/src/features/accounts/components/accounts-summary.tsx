import { type Account, creditLines } from "@trace/shared/accounts";
import { formatWhole } from "@trace/shared/money";
import { type NetWorth } from "@trace/shared/net-worth";
import { StatStrip } from "@/components/layout/stat-strip";
import { StatTile } from "@/components/layout/stat-tile";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { accountsFacts } from "../utils/accounts-summary";
import { dueIn } from "../utils/card-dates";
import { SUMMARY_GRID } from "../utils/summary-grid";
import { NetWorthHero } from "./net-worth-hero";

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The top: net worth as the wide card (range switch, trend, what it is made of), beside compact tiles for money you have, owed on cards and credit still available (per limit, ADR 0028). On a phone the tiles sit two across under it. */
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
      <StatStrip className={SUMMARY_GRID}>
        <StatTile density="compact" label="Money you have" value={mask(formatWhole(worth.own))} note={`Across ${plural(facts.moneyAccounts, "account", "accounts")}`} />
        <StatTile density="compact" label="Owed on cards" value={mask(formatWhole(worth.owed))} tone={worth.owed > 0 ? "expense" : "ink"} note={owedNote} />
        {lines.length ? <StatTile density="compact" label="Credit available" value={mask(formatWhole(available))} note={facts.limitUsedPercent !== null ? `${facts.limitUsedPercent}% of limit used` : "Of your card limits"} /> : null}
      </StatStrip>
    </div>
  );
}
