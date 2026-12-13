import { formatMoney } from "@trace/shared/money";
import { CircleAlert } from "lucide-react";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";
import { BUCKET_COLORS } from "@trace/shared/plan-buckets";
import { type CustomSplitText, SPLIT_PRESETS, type SplitChoice, splitAmounts } from "@trace/shared/plan-split";
import { chosenSplit } from "@/utils/plan-setup";

const CHOICES: { value: SplitChoice; label: string }[] = [...SPLIT_PRESETS.map((p) => ({ value: p.id, label: p.id })), { value: "custom", label: "Custom" }, { value: "off", label: "Don't split" }];
const PARTS = [
  { key: "needs", label: "Needs", color: BUCKET_COLORS.need },
  { key: "wants", label: "Wants", color: BUCKET_COLORS.want },
  { key: "savings", label: "Savings", color: BUCKET_COLORS.savings },
] as const;

/**
 * "Split it (optional)": the presets, Custom (three percents adding up to 100) and "Don't split" as a real choice.
 * Under them, what each part comes to on the take-home figure, when there is one.
 */
export function SplitPicker({
  choice,
  custom,
  income,
  error,
  onChoice,
  onCustom,
}: {
  choice: SplitChoice;
  custom: CustomSplitText;
  /** Take-home pay in paise, for the preview; null when not typed. */
  income: number | null;
  error?: string;
  onChoice: (choice: SplitChoice) => void;
  onCustom: (custom: CustomSplitText) => void;
}) {
  const split = chosenSplit({ choice, custom });
  const amounts = split.ok && split.split && income ? splitAmounts(income, split.split) : null;
  return (
    <fieldset data-field="split" className="flex flex-col gap-2.5">
      <legend className="text-subhead">
        Split it <span className="font-normal text-ink2">(optional)</span>
      </legend>
      <p className="text-footnote text-ink2">Sort your pay into needs, wants and savings. Your budgets stay as they are.</p>
      <div className="flex flex-wrap gap-2">
        {CHOICES.map((c) => (
          <label
            key={c.value}
            className={cn(
              "tabular flex min-h-11 cursor-pointer items-center rounded-full px-4 text-subhead ring-1 transition-colors has-focus-visible:ring-3 has-focus-visible:ring-ring/40",
              choice === c.value ? "bg-primary text-primary-foreground ring-primary" : "text-ink ring-line2 hover:bg-card2",
            )}
          >
            <input type="radio" name="plan-split" className="sr-only" checked={choice === c.value} onChange={() => onChoice(c.value)} />
            {c.label}
          </label>
        ))}
      </div>
      {choice === "custom" ? (
        <div className="grid grid-cols-3 gap-2">
          {PARTS.map((p) => (
            <div key={p.key} className="flex min-w-0 flex-col gap-1">
              <label htmlFor={`split-${p.key}`} className="flex items-center gap-1.5 text-footnote text-ink2">
                <span className="size-2 rounded-full" style={{ backgroundColor: p.color }} aria-hidden="true" />
                {p.label} %
              </label>
              <Input
                id={`split-${p.key}`}
                inputMode="numeric"
                maxLength={3}
                value={custom[p.key]}
                aria-invalid={!!error}
                aria-describedby={error ? "split-error" : undefined}
                onChange={(e) => onCustom({ ...custom, [p.key]: e.target.value.replace(/\D/g, "") })}
                className="tabular"
              />
            </div>
          ))}
        </div>
      ) : null}
      {error ? (
        <p id="split-error" className="flex items-start gap-1.5 text-footnote text-expense">
          <CircleAlert className="mt-0.5 size-3.5 shrink-0" aria-hidden="true" />
          {error}
        </p>
      ) : null}
      {amounts ? (
        <p className="tabular flex flex-wrap gap-x-4 gap-y-1 text-footnote text-ink" aria-live="polite">
          {PARTS.map((p) => (
            <span key={p.key} className="flex items-center gap-1.5">
              <span className="size-2 rounded-full" style={{ backgroundColor: p.color }} aria-hidden="true" />
              {p.label} {formatMoney(amounts[p.key], { whole: true })}
            </span>
          ))}
        </p>
      ) : choice === "off" ? (
        <p className="text-footnote text-ink2">Left to spend still works without a split.</p>
      ) : null}
    </fieldset>
  );
}
