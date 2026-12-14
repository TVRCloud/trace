import { type Account, creditLines } from "@trace/shared/accounts";
import { formatWhole } from "@trace/shared/money";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { Skeleton } from "@/components/ui/skeleton";
import { SkeletonText } from "@/components/ui/skeleton-text";
import { TextLink } from "@/components/ui/text-link";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { accountsSummary } from "../utils/accounts-summary";
import { MINI_CARD_FRAME, MiniAccountCard } from "./mini-account-card";

/** Home's "Your cards and accounts": the first three accounts as small drawn cards, and a line of what you have, owe on cards and can still use. */
export function AccountsCard({ accounts }: { accounts: Account[] }) {
  const { mask } = useHideBalance();
  const summary = accountsSummary(accounts);
  const lines = new Map(creditLines(accounts.filter((a) => a.archivedAt === null)).map((l) => [l.id, l]));
  const figures = [
    { label: "Money you have", value: summary.own },
    { label: "Owed on cards", value: summary.owed },
    ...(summary.available !== null ? [{ label: "Credit available", value: summary.available }] : []),
  ];
  return (
    <Card aria-labelledby="home-accounts">
      <CardHeader id="home-accounts" title="Your cards and accounts" action={<TextLink to="/accounts">See all</TextLink>} />
      <ul className="grid flex-1 grid-cols-[repeat(auto-fit,minmax(min(100%,9.5rem),1fr))] content-center gap-3">
        {accounts.slice(0, 3).map((a) => (
          <li key={a.id} className="min-w-0">
            <MiniAccountCard account={a} line={a.card ? lines.get(a.card.creditLineId) : undefined} />
          </li>
        ))}
      </ul>
      <dl className="tabular flex flex-wrap justify-between gap-x-5 gap-y-1.5 border-t border-line2 pt-3 text-footnote text-ink2">
        {figures.map((f) => (
          <div key={f.label} className="flex gap-1.5">
            <dt>{f.label}</dt>
            <dd className="font-semibold text-ink">{mask(formatWhole(f.value))}</dd>
          </div>
        ))}
      </dl>
    </Card>
  );
}

/**
 * The card while accounts load, in its real shape: the same header, the three card faces (the same box, `MINI_CARD_FRAME`)
 * and the totals line cut from text of the real size, so it is as tall as the loaded card and the row below doesn't jump.
 */
export function AccountsCardSkeleton() {
  return (
    <Card aria-busy="true" aria-labelledby="home-accounts">
      <CardHeader
        id="home-accounts"
        title="Your cards and accounts"
        action={
          <span className="text-subhead font-medium">
            <SkeletonText>See all</SkeletonText>
          </span>
        }
      />
      <span className="sr-only" role="status">
        Loading your accounts
      </span>
      <ul aria-hidden="true" className="grid flex-1 grid-cols-[repeat(auto-fit,minmax(min(100%,9.5rem),1fr))] content-center gap-3">
        {[0, 1, 2].map((i) => (
          <li key={i} className="min-w-0">
            <Skeleton className={MINI_CARD_FRAME} />
          </li>
        ))}
      </ul>
      <div aria-hidden="true" className="tabular flex flex-wrap justify-between gap-x-5 gap-y-1.5 border-t border-line2 pt-3 text-footnote">
        {["Money you have", "Owed on cards", "Credit available"].map((label) => (
          <div key={label} className="flex gap-1.5">
            <SkeletonText>{label}</SkeletonText>
            <SkeletonText>₹0,000</SkeletonText>
          </div>
        ))}
      </div>
    </Card>
  );
}
