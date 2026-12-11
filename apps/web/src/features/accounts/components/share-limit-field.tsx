import type { Account } from "@trace/shared/accounts";
import { RadioGroup as RadioGroupPrimitive } from "radix-ui";
import { AccountPicker } from "@/components/pickers/account-picker";
import { cn } from "@/lib/utils";

type Props = {
  /** The yes or no to "Shares its limit with another card". */
  shares: boolean;
  /** The card it shares with, "" for none yet. */
  partnerId: string;
  /** The cards it may share with: shareableCards for this card's bank (plus the one it already shares with). */
  partners: readonly Account[];
  /** No bank set, so every card is listed: say that picking the bank narrows it. */
  bankHint: boolean;
  error?: string;
  onAnswer: (shares: boolean) => void;
  onChoose: (id: string) => void;
};

const ANSWERS = [
  { value: "no", label: "No" },
  { value: "yes", label: "Yes" },
] as const;

/**
 * "Shares its limit with another card" (ADR 0028): a plain no by default; a yes lists the cards of this card's
 * bank, each shown with its bank and last 4 digits so two cards of one bank read apart.
 */
export function ShareLimitField({ shares, partnerId, partners, bankHint, error, onAnswer, onChoose }: Props) {
  const describedBy = [error ? "account-card-share-error" : null, bankHint ? "account-card-share-hint" : null].filter(Boolean).join(" ") || undefined;
  return (
    <div data-field="shareLimitWith" className="flex flex-col gap-2">
      <p id="account-card-share-question" className="text-subhead text-ink">
        Shares its limit with another card
      </p>
      {/* Radix radio group: one tab stop, arrow keys and Home/End move and choose. */}
      <RadioGroupPrimitive.Root
        aria-labelledby="account-card-share-question"
        orientation="horizontal"
        value={shares ? "yes" : "no"}
        onValueChange={(next) => onAnswer(next === "yes")}
        className="flex gap-1 rounded-full bg-card2 p-1"
      >
        {ANSWERS.map((a) => (
          <RadioGroupPrimitive.Item
            key={a.value}
            value={a.value}
            className={cn(
              "h-9 flex-1 rounded-full text-footnote font-semibold outline-none focus-visible:ring-3 focus-visible:ring-ring/40",
              (shares ? "yes" : "no") === a.value ? "bg-primary text-primary-foreground" : "text-ink2 hover:text-ink",
            )}
          >
            {a.label}
          </RadioGroupPrimitive.Item>
        ))}
      </RadioGroupPrimitive.Root>
      {shares ? (
        <div className="flex flex-col gap-1.5">
          <span id="account-card-share-label" className="text-footnote text-ink2">
            Card it shares with
          </span>
          <AccountPicker
            id="account-card-share"
            label="Card it shares with"
            labelId="account-card-share-label"
            accounts={partners}
            value={partnerId}
            onChange={onChoose}
            invalid={!!error}
            describedBy={describedBy}
          />
          {error ? (
            <p id="account-card-share-error" role="alert" className="text-footnote text-expense">
              {error}
            </p>
          ) : null}
          {bankHint ? (
            <p id="account-card-share-hint" className="text-footnote text-ink2">
              Pick the bank to see only its cards.
            </p>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}
