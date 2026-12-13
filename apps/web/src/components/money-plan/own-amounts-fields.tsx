import { CircleAlert } from "lucide-react";
import { Input } from "@/components/ui/input";

/**
 * "My own daily amount" (the old daily limit, ADR 0037): when set, Home's Left to spend today uses it instead of the
 * plan's per-day figure. The weekly amount is shown on the Weekly recap. Both in rupees; empty means none.
 */
export function OwnAmountsFields({
  daily,
  weekly,
  errors,
  onDaily,
  onWeekly,
}: {
  daily: string;
  weekly: string;
  errors: { daily?: string; weekly?: string };
  onDaily: (text: string) => void;
  onWeekly: (text: string) => void;
}) {
  return (
    <fieldset className="flex flex-col gap-3">
      <legend className="text-subhead">My own amounts (optional)</legend>
      <p className="text-footnote text-ink2">Use a daily amount of your own on Home instead of the plan's figure. Leave empty for none.</p>
      <Field id="plan-daily" field="daily" label="My own daily amount" value={daily} error={errors.daily} onChange={onDaily} />
      <Field id="plan-weekly" field="weekly" label="Weekly amount, shown on your Weekly recap" value={weekly} error={errors.weekly} onChange={onWeekly} />
    </fieldset>
  );
}

function Field({ id, field, label, value, error, onChange }: { id: string; field: string; label: string; value: string; error?: string; onChange: (text: string) => void }) {
  return (
    <div data-field={field} className="flex flex-col gap-1.5">
      <label htmlFor={id} className="text-footnote text-ink2">
        {label}
      </label>
      <Input
        id={id}
        inputMode="decimal"
        autoComplete="off"
        placeholder="None"
        value={value}
        aria-invalid={!!error}
        aria-describedby={error ? `${id}-error` : undefined}
        onChange={(e) => onChange(e.target.value.replace(/[^\d.]/g, ""))}
        className="tabular"
      />
      {error ? (
        <p id={`${id}-error`} className="flex items-start gap-1.5 text-footnote text-expense">
          <CircleAlert className="mt-0.5 size-3.5 shrink-0" aria-hidden="true" />
          {error}
        </p>
      ) : null}
    </div>
  );
}
