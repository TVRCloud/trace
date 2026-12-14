import { balanceText, cardFigure, cardNote, signedMoney } from "@trace/shared/money-display";
import { ACCOUNT_TYPE_LABELS, type Account } from "@trace/shared/accounts";
import { cardFaces } from "@trace/ui-tokens";
import { Nfc } from "lucide-react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { cn } from "@/lib/utils";
import { ACCOUNT_ICONS } from "@/components/brand/account-icon";

type Face = Pick<Account, "name" | "type" | "color" | "balance" | "card" | "matchDigits">;

/** The card's two colours: the person's colour, else the network's, else the type's (old AccountCard). */
function faceColors(account: Face): [string, string] {
  if (account.color) {
    const c = `var(--t-row-${account.color})`;
    return [`color-mix(in oklch, ${c}, white 12%)`, `color-mix(in oklch, ${c}, black 50%)`];
  }
  const network = account.type === "credit_card" && account.card?.network ? cardFaces.network[account.card.network] : null;
  const [from, to] = network ?? cardFaces.type[account.type];
  return [from, to];
}

/**
 * The drawn account card from the old app: a dark metal or jewel-tone face,
 * chip and contactless mark on plastic (bank, savings, cards), the type icon
 * otherwise, name and balance at the foot. Fluid: it fills its container.
 */
export function CardFace({ account, className }: { account: Face; className?: string }) {
  const { mask } = useHideBalance();
  const [from, to] = faceColors(account);
  const plastic = account.type === "credit_card" || account.type === "bank" || account.type === "savings";
  const last = account.card?.lastFour ?? (plastic ? account.matchDigits[0] : undefined);
  const title = account.type === "credit_card" && account.card?.nameOnCard ? account.card.nameOnCard : account.name || "New account";
  const Icon = ACCOUNT_ICONS[account.type];
  // A card shows what is owed as "₹22,601 owed" (never a minus, never "−₹0"); other accounts show their signed balance.
  const figure = account.type === "credit_card" ? cardFigure(account.balance, { whole: true }) : null;
  const note = figure ? cardNote(figure.state) : null;
  const label = `${ACCOUNT_TYPE_LABELS[account.type]} ${account.name}${last ? ` ending ${last}` : ""}, ${balanceText(account, { whole: true })}`;
  return (
    <div
      role="img"
      aria-label={label}
      className={cn("relative isolate flex aspect-[1.586] w-full flex-col overflow-hidden rounded-lg p-[6%] text-white", className)}
      style={{ background: `linear-gradient(135deg, ${from}, ${to})` }}
    >
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 -z-10"
        style={{
          backgroundImage:
            "linear-gradient(135deg, rgb(255 255 255 / 0.16), transparent 55%, rgb(255 255 255 / 0.05)), radial-gradient(circle at 92% 10%, transparent 54%, rgb(255 255 255 / 0.12) 55%, transparent 56%), radial-gradient(circle at 92% 10%, transparent 84%, rgb(255 255 255 / 0.07) 85%, transparent 86%)",
        }}
      />
      <div className="flex items-center gap-2" aria-hidden="true">
        {plastic ? (
          <>
            <span className="h-[1.6em] w-[2.2em] rounded-[0.3em]" style={{ background: `linear-gradient(135deg, ${cardFaces.chip[0]}, ${cardFaces.chip[1]})` }} />
            <Nfc className="size-5 text-white/85" />
          </>
        ) : (
          <Icon className="size-5 text-white/90" />
        )}
        {last ? <span className="tabular ml-auto text-footnote font-semibold text-white/85">•••• {last}</span> : null}
      </div>
      <div className="mt-auto min-w-0" aria-hidden="true">
        <p className="truncate text-footnote text-white/80">{title}</p>
        <div className="flex items-end justify-between gap-2">
          <p className="flex min-w-0 items-baseline gap-1.5">
            <span className="tabular truncate font-display text-title3">{mask(figure ? figure.amount : signedMoney(account.balance, { whole: true }))}</span>
            {note ? <span className="shrink-0 text-caption text-white/80">{note}</span> : null}
          </p>
          {account.type === "credit_card" && account.card?.network ? (
            <span className="shrink-0 text-caption font-semibold tracking-wide text-white/85">{networkMark(account.card.network)}</span>
          ) : null}
        </div>
      </div>
    </div>
  );
}

function networkMark(network: NonNullable<NonNullable<Account["card"]>["network"]>): string {
  return { visa: "VISA", mastercard: "mastercard", amex: "AMEX", rupay: "RuPay", discover: "DISCOVER", diners: "Diners" }[network];
}
