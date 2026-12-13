import { RECURRING_UNITS, UNIT_LABELS } from "@trace/shared/recurring";
import { useToday } from "@/hooks/use-today";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import type { RecurringFormErrors, RecurringFormValues } from "../utils/recurring-form";

type Set = <K extends keyof RecurringFormValues>(key: K, value: RecurringFormValues[K]) => void;

/** How often a series repeats, from when, and until when; each field with its own error. */
export function RecurringScheduleFields({ values, errors, set }: { values: RecurringFormValues; errors: RecurringFormErrors; set: Set }) {
  const every = Number(values.every);
  const today = useToday();
  return (
    <fieldset className="flex flex-col gap-2">
      <legend className="mb-1 text-subhead">Repeats every</legend>
      <div className="grid grid-cols-[minmax(0,5rem)_minmax(0,1fr)] gap-2">
        <Input
          id="rc-every"
          aria-label="Number"
          inputMode="numeric"
          autoComplete="off"
          value={values.every}
          aria-invalid={!!errors.every}
          aria-describedby={errors.every ? "rc-every-error" : undefined}
          onChange={(e) => set("every", e.target.value.replace(/\D/g, "").slice(0, 3))}
          className="text-center"
        />
        <NativeSelect aria-label="Unit" value={values.unit} onChange={(e) => set("unit", e.target.value as RecurringFormValues["unit"])}>
          {RECURRING_UNITS.map((u) => (
            <option key={u} value={u}>
              {every === 1 ? UNIT_LABELS[u].one : UNIT_LABELS[u].many}
            </option>
          ))}
        </NativeSelect>
      </div>
      {errors.every ? <p id="rc-every-error" role="alert" className="text-footnote text-expense">{errors.every}</p> : null}
      <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
        <div>
          <label htmlFor="rc-start" className="text-footnote text-ink2">
            Starts
          </label>
          <Input id="rc-start" type="date" value={values.startDate} onChange={(e) => set("startDate", e.target.value)} aria-invalid={!!errors.startDate} aria-describedby={errors.startDate ? "rc-start-error" : undefined} />
          {errors.startDate ? <p id="rc-start-error" role="alert" className="mt-1 text-footnote text-expense">{errors.startDate}</p> : null}
        </div>
        <div>
          <label htmlFor="rc-end" className="text-footnote text-ink2">
            Ends (optional)
          </label>
          <Input
            id="rc-end"
            type="date"
            min={values.startDate || today}
            value={values.endDate}
            onChange={(e) => set("endDate", e.target.value)}
            aria-invalid={!!errors.endDate}
            aria-describedby={errors.endDate ? "rc-end-error" : undefined}
          />
          {errors.endDate ? <p id="rc-end-error" role="alert" className="mt-1 text-footnote text-expense">{errors.endDate}</p> : null}
        </div>
      </div>
    </fieldset>
  );
}
