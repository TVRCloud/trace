import { Link } from "@tanstack/react-router";
import { ACCOUNT_TYPE_LABELS, type Account, type CreditLine, atLineBalance } from "@trace/shared/accounts";
import { shortDay } from "@trace/shared/dates";
import { cardFigure, signedMoney } from "@trace/shared/money-display";
import { Wifi } from "lucide-react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { accountDigits, accountInstitution } from "@/utils/account-picker";
import { cn } from "@/lib/utils";
import { type CardLook, cardLook } from "../utils/account-look";
import type { CarouselSlot } from "../utils/carousel";

const LOOKS: Record<CardLook, string> = {
  dark: "bg-[radial-gradient(110%_130%_at_100%_0%,var(--t-face-dark-start)_0%,var(--t-face-dark-mid)_45%,var(--t-face-dark-end)_100%)] text-on-face-dark ring-fixed-white/15",
  ember: "bg-[radial-gradient(120%_140%_at_100%_0%,var(--t-ember-start)_0%,var(--t-hero)_45%,var(--t-ember-end)_100%)] text-on-hero ring-fixed-white/25",
  light: "bg-gradient-to-br from-face-light-start to-face-light-end text-on-face-light ring-fixed-white/40",
};
const RADIUS = ["rounded-[1.75rem]", "rounded-[1.5rem]", "rounded-[1.375rem]"] as const;

/** The three wave lines on the dark face (decoration). */
function Waves() {
  return (
    <svg aria-hidden="true" viewBox="0 0 300 180" preserveAspectRatio="none" className="pointer-events-none absolute inset-0 size-full opacity-50">
      {[0, 15, 30].map((d, i) => (
        <path key={d} d={`M-10 ${120 + d} C 60 ${80 + d}, 120 ${160 + d}, 190 ${110 + d} S 290 ${60 + d}, 320 ${90 + d}`} fill="none" stroke="var(--t-fixed-white)" strokeOpacity={[0.12, 0.09, 0.06][i]} strokeWidth="1.2" />
      ))}
    </svg>
  );
}

/** The concentric rings on the ember and light faces (decoration). */
function Rings() {
  return (
    <svg aria-hidden="true" viewBox="0 0 120 120" className="pointer-events-none absolute -right-[1.875rem] -top-[1.875rem] size-[9.375rem] opacity-30">
      {[58, 44, 30].map((r) => (
        <circle key={r} cx="60" cy="60" r={r} fill="none" stroke="var(--t-fixed-near-black)" strokeWidth="1" />
      ))}
    </svg>
  );
}

/** The chip on a plastic card, drawn from tokens. */
function Chip() {
  return (
    <span aria-hidden="true" className="relative block h-[1.625rem] w-[2.125rem] shrink-0 rounded-[0.4375rem] bg-gradient-to-br from-chip-light via-chip-dark to-chip-light ring-1 ring-inset ring-fixed-near-black/20">
      <span className="absolute inset-y-0 left-2.5 border-l border-fixed-near-black/20" />
      <span className="absolute inset-y-0 right-2.5 border-l border-fixed-near-black/20" />
      <span className="absolute inset-x-0 top-3 border-t border-fixed-near-black/20" />
    </span>
  );
}

/**
 * One drawn card of the stack. The front card is a link to that account's payments and shows everything: bank and kind,
 * the contactless mark, the chip and last digits, and the balance (a card: what is owed, with its due date when known).
 * A card behind is a button that brings it forward and shows only its name and amount. Positions are rem values from
 * `carouselSlots`; the glide stops under "reduce motion".
 */
export function AccountFaceCard({ account: own, line, slot, dueDate, today, onPick }: { account: Account; line?: CreditLine; slot: CarouselSlot; dueDate?: string | null; today: string; onPick: () => void }) {
  const { mask } = useHideBalance();
  const a = atLineBalance(own, line);
  const look = cardLook(a.type);
  const owes = a.type === "credit_card";
  const figure = owes ? cardFigure(a.balance, { whole: true }) : null;
  const amount = mask(figure ? figure.amount : signedMoney(a.balance, { whole: true }));
  const label = figure ? (figure.state === "in_credit" ? "In credit" : figure.state === "settled" ? "Settled" : "Owed now") : "Balance";
  const bank = (accountInstitution(a)?.name ?? a.name).toUpperCase();
  const kind = ACCOUNT_TYPE_LABELS[a.type];
  const digits = accountDigits(a);
  const style = { top: `${slot.topRem}rem`, left: `${slot.insetRem}rem`, right: `${slot.insetRem}rem`, height: `${slot.heightRem}rem`, zIndex: slot.zIndex };
  const cls = cn(
    "absolute overflow-hidden ring-1 ring-inset transition-[top,left,right,height] duration-[350ms] ease-settle motion-reduce:transition-none",
    LOOKS[look],
    RADIUS[Math.min(slot.slot, 2)],
    slot.front ? "shadow-[0_-0.5rem_1.75rem_color-mix(in_oklab,var(--t-fixed-near-black)_65%,transparent),inset_0_1px_0_color-mix(in_oklab,var(--t-fixed-white)_12%,transparent)]" : "shadow-[0_-0.25rem_1rem_color-mix(in_oklab,var(--t-fixed-near-black)_35%,transparent)]",
    slot.hidden && "pointer-events-none opacity-0",
  );
  const inner = "relative flex h-full w-full flex-col rounded-[inherit] text-left outline-none focus-visible:ring-3 focus-visible:ring-ring";
  const top = slot.front ? (
    <span className="relative flex w-full items-center justify-between gap-2">
      <span className="truncate text-footnote font-extrabold tracking-wider">
        {bank} <span className="font-semibold tracking-normal opacity-70">{kind}</span>
      </span>
      <Wifi className="size-4 shrink-0 rotate-90 opacity-80" aria-hidden="true" />
    </span>
  ) : (
    <span className="relative flex h-[1.875rem] w-full items-center justify-between gap-3">
      <span className="min-w-0 flex-1 truncate text-footnote font-extrabold tracking-wide">{a.name}</span>
      <span className="tabular shrink-0 font-display text-footnote font-extrabold">{figure ? `${amount}${figure.state === "owed" ? " owed" : ""}` : amount}</span>
    </span>
  );
  const decoration = (
    <>
      {look === "dark" ? (
        <>
          <Waves />
          <span aria-hidden="true" className="pointer-events-none absolute -bottom-14 -left-10 size-48 rounded-full bg-[radial-gradient(closest-side,color-mix(in_oklab,var(--t-hero)_20%,transparent),transparent)]" />
        </>
      ) : (
        <Rings />
      )}
    </>
  );
  return (
    <div className={cls} style={style} inert={slot.hidden}>
      {slot.front ? decoration : null}
      {slot.front ? (
        <Link to="/transactions" search={{ accountId: own.id }} aria-current="true" aria-label={`${a.name}, ${kind}. ${label} ${amount}. Open its payments`} data-front-card className={cn(inner, "justify-between px-5 py-[1.125rem]")}>
          {top}
          <span className="relative flex w-full items-center gap-3.5">
            <Chip />
            {digits ? <span className="tabular font-display text-footnote font-bold tracking-[0.14em] opacity-80">•••• •••• {digits}</span> : null}
          </span>
          <span className="relative flex w-full items-end justify-between gap-2">
            <span className="min-w-0 text-left">
              <span className="block text-caption2 font-semibold opacity-75">{label}</span>
              <span className="tabular block truncate font-display text-[1.875rem] font-extrabold leading-[1.1]">{amount}</span>
            </span>
            {dueDate ? <span className="shrink-0 rounded-chip bg-fixed-white/30 px-2 py-0.5 text-caption2 font-bold text-on-face-light">Due {shortDay(dueDate, today, { year: false })}</span> : null}
          </span>
        </Link>
      ) : (
        <button type="button" onClick={onPick} aria-label={`Show ${a.name}, ${kind}`} className={cn(inner, "justify-start px-4")}>
          {top}
        </button>
      )}
    </div>
  );
}
