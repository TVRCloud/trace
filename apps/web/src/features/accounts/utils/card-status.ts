import type { Account } from "@trace/shared/accounts";
import { cardFigure } from "@trace/shared/money-display";
import { dueIn, daysUntilDay } from "./card-dates";

/**
 * Where a card stands: what is owed and when the next payment is due while something is owed, else that nothing is
 * (or that it is in credit). `mask` hides the amount while balances are hidden.
 */
export function statusOf(account: Pick<Account, "balance" | "card">, today: string, mask: (text: string) => string): { text: string; tone: string } {
  const figure = cardFigure(account.balance, { whole: true });
  if (figure.state === "in_credit") return { text: "In credit", tone: "text-income" };
  if (figure.state === "settled") return { text: "Nothing owed", tone: "text-ink2" };
  const day = account.card?.dueDay;
  const owed = mask(`${figure.amount} owed`);
  return { text: day ? `${owed} · ${dueIn(daysUntilDay(day, today))}` : owed, tone: "text-ink" };
}
