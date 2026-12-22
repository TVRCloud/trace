import { type Account, creditLines } from "@trace/shared/accounts";
import { ArrowLeftRight, ChevronLeft, ChevronRight, Plus } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";
import { useShell } from "@/components/layout/shell-context";
import { Panel, PanelHeader } from "@/components/layout/panel";
import { Button } from "@/components/ui/button";
import { EMBER_BUTTON, WELL_BUTTON } from "@/components/ui/ember-button";
import { cn } from "@/lib/utils";
import { carouselHeightRem, carouselSlots, positionText, stepActive } from "../utils/carousel";
import { AccountFaceCard } from "./account-face-card";

const STEP = "grid size-8 place-items-center rounded-sm bg-well text-ink2 ring-1 ring-line2 outline-none hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 pointer-coarse:size-11";

/**
 * "My accounts": the stacked card carousel. The front card shows everything, the ones behind only name and amount;
 * press a back card or the arrows (also the left and right arrow keys on the stack) to bring one forward. Dots and "1 of 3"
 * say where you are. Move money and New entry start from the card in front. `dueDates` maps a credit line to its due date.
 */
export function AccountsCarousel({ accounts, dueDates, today }: { accounts: Account[]; dueDates: ReadonlyMap<string, string>; today: string }) {
  const { openNewEntry } = useShell();
  const [active, setActive] = useState(0);
  const stack = useRef<HTMLDivElement>(null);
  // Pressing a back card replaces that button with the new front card's link: put focus on it so a keyboard user is not dropped.
  const refocus = useRef(false);
  useEffect(() => {
    if (!refocus.current) return;
    refocus.current = false;
    stack.current?.querySelector<HTMLElement>("[data-front-card]")?.focus({ preventScroll: true });
  }, [active]);
  const count = accounts.length;
  const current = Math.min(active, count - 1);
  const slots = useMemo(() => carouselSlots(count, current), [count, current]);
  const lines = useMemo(() => new Map(creditLines(accounts).map((l) => [l.id, l])), [accounts]);
  const front = accounts[current];
  if (!front) return null;
  const go = (delta: number) => setActive(stepActive(current, delta, count));
  return (
    <Panel as="article" tint aria-labelledby="home-accounts-stack">
      <PanelHeader
        id="home-accounts-stack"
        title="My accounts"
        count={count}
        action={
          count > 1 ? (
            <div className="flex items-center gap-1.5">
              <button type="button" onClick={() => go(-1)} aria-label="Previous account" className={STEP}>
                <ChevronLeft className="size-4" aria-hidden="true" />
              </button>
              <span className="tabular min-w-9 text-center text-caption2 font-semibold text-ink2" aria-live="polite">
                {positionText(current, count)}
              </span>
              <button type="button" onClick={() => go(1)} aria-label="Next account" className={STEP}>
                <ChevronRight className="size-4" aria-hidden="true" />
              </button>
            </div>
          ) : null
        }
      />
      <div
        role="group"
        aria-label="Account cards"
        onKeyDown={(e) => {
          if (e.key === "ArrowLeft") go(-1);
          else if (e.key === "ArrowRight") go(1);
        }}
        ref={stack}
        className="relative mt-4"
        style={{ height: `${carouselHeightRem(count)}rem` }}
      >
        {accounts.map((a, i) => (
          <AccountFaceCard
            key={a.id}
            account={a}
            line={a.card ? lines.get(a.card.creditLineId) : undefined}
            slot={slots[i]!}
            dueDate={a.card ? dueDates.get(a.card.creditLineId) : null}
            today={today}
            onPick={() => {
              refocus.current = true;
              setActive(i);
            }}
          />
        ))}
      </div>
      {count > 1 ? (
        <div aria-hidden="true" className="mt-3 flex justify-center gap-1.5">
          {accounts.map((a, i) => (
            <span key={a.id} className={cn("h-1.5 rounded-full transition-[width] duration-300 motion-reduce:transition-none", i === current ? "w-[1.125rem] bg-hero" : "w-1.5 bg-chart-spent")} />
          ))}
        </div>
      ) : null}
      <div className="mt-3 flex gap-2.5">
        <Button variant="ghost" className={cn(WELL_BUTTON, "flex-1 justify-center")} onClick={() => openNewEntry({ type: "transfer", accountId: front.id })}>
          <ArrowLeftRight aria-hidden="true" />
          Move money
        </Button>
        <Button variant="ghost" className={cn(EMBER_BUTTON, "flex-1 justify-center")} onClick={() => openNewEntry({ accountId: front.id })}>
          <Plus strokeWidth={2.6} aria-hidden="true" />
          New entry
        </Button>
      </div>
    </Panel>
  );
}
