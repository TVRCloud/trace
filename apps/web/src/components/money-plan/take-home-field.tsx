import { amountInputValue, formatMoney } from "@trace/shared/money";
import { CircleAlert } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { groupedRupees } from "@/utils/plan-setup";

/**
 * Take-home pay a month: ₹ prefix, numeric keypad, Indian grouping on blur. When the last 3 months have an
 * average, it is offered in one tap. Empty means "use the average".
 */
export function TakeHomeField({ value, onChange, error, average }: { value: string; onChange: (text: string) => void; error?: string; average: number | null }) {
  return (
    <div data-field="income" className="flex flex-col gap-1.5">
      <label htmlFor="plan-income" className="text-subhead">
        Take-home pay a month
      </label>
      <div className="relative">
        <span className="pointer-events-none absolute top-1/2 left-4 -translate-y-1/2 text-body text-ink2" aria-hidden="true">
          ₹
        </span>
        <Input
          id="plan-income"
          inputMode="decimal"
          autoComplete="off"
          placeholder={average ? amountInputValue(average) : "88,000"}
          value={value}
          aria-invalid={!!error}
          aria-describedby={`plan-income-hint${error ? " plan-income-error" : ""}`}
          onChange={(e) => onChange(e.target.value.replace(/[^\d.,]/g, ""))}
          onBlur={() => onChange(groupedRupees(value))}
          className="tabular pl-8"
        />
      </div>
      {error ? (
        <p id="plan-income-error" className="flex items-start gap-1.5 text-footnote text-expense">
          <CircleAlert className="mt-0.5 size-3.5 shrink-0" aria-hidden="true" />
          {error}
        </p>
      ) : null}
      <p id="plan-income-hint" className="text-footnote text-ink2">
        What lands in your account after tax and PF.{" "}
        {value.trim() === "" ? (average ? "Left empty, your 3-month average is used." : "Left empty, your budgets are used.") : null}
      </p>
      {average ? (
        <p className="flex flex-wrap items-center gap-x-2 text-footnote text-ink2">
          <span>Your last 3 months averaged {formatMoney(average, { whole: true })}.</span>
          <Button type="button" variant="link" size="sm" className="h-auto p-0" onClick={() => onChange(groupedRupees(amountInputValue(Math.round(average / 100) * 100)))}>
            Use that
          </Button>
        </p>
      ) : null}
    </div>
  );
}
