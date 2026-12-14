import { formatMoney, parseAmount } from "@trace/shared/money";
import type { TransactionType } from "@trace/shared/transactions";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";

const AMOUNT_TEXT = /^\d{0,9}(\.\d{0,2})?$/;

/** The big amount of the transaction form: signed and coloured by kind, the formatted value under it, its own error. */
export function AmountField({ type, value, onChange, error, autoFocus }: { type: TransactionType; value: string; onChange: (text: string) => void; error?: string; autoFocus?: boolean }) {
  const amount = parseAmount(value) ?? 0;
  const tone = type === "expense" ? "text-expense" : type === "income" ? "text-income" : "text-ink";
  const sign = type === "expense" ? "−" : type === "income" ? "+" : "";
  return (
    <>
      <label htmlFor="tx-amount" className="sr-only">
        Amount
      </label>
      <div className={cn("flex items-baseline justify-center gap-1 font-display", tone)}>
        <span className="text-figure" aria-hidden="true">
          {sign}
        </span>
        <span className="text-figure" aria-hidden="true">
          ₹
        </span>
        <Input
          id="tx-amount"
          aria-label="Amount"
          inputMode="decimal"
          autoComplete="off"
          autoFocus={autoFocus}
          placeholder="0"
          value={value}
          aria-invalid={!!error}
          aria-describedby={error ? "tx-amount-error" : undefined}
          onChange={(e) => {
            const text = e.target.value.replace(/[^\d.]/g, "");
            if (AMOUNT_TEXT.test(text)) onChange(text);
          }}
          // The box is as wide as what is typed (in ch), so sign, rupee and digits stay one centred group.
          style={{ width: `${Math.max(value.length, 1) + 1}ch` }}
          className={cn("tabular h-auto min-w-0 max-w-full border-0 bg-transparent p-0 text-left font-display text-figure focus-visible:ring-0", tone)}
        />
      </div>
      <p className="text-center text-footnote text-ink2" aria-live="polite">
        {amount ? formatMoney(amount) : " "}
      </p>
      {error ? (
        <p id="tx-amount-error" role="alert" className="text-center text-footnote text-expense">
          {error}
        </p>
      ) : null}
    </>
  );
}
