import { ALERT_MAX, ALERT_MIN } from "@trace/shared/budgets";
import { SwitchRow } from "@/components/ui/switch-row";
import type { BudgetFormValues } from "../utils/budget-form";

/** A budget's extra settings: when to warn, carry over what is left, and Active. */
export function BudgetOptions({ values, set }: { values: BudgetFormValues; set: <K extends keyof BudgetFormValues>(key: K, value: BudgetFormValues[K]) => void }) {
  return (
    <div className="flex flex-col gap-3 rounded-lg bg-card2 p-4">
      <label htmlFor="budget-alert" className="text-subhead">
        Warn me at {values.alert}% of the limit
      </label>
      <input id="budget-alert" type="range" min={ALERT_MIN} max={ALERT_MAX} step={5} value={values.alert} onChange={(e) => set("alert", Number(e.target.value))} className="accent-primary pointer-coarse:h-11" />
      <SwitchRow label="Carry over what is left" hint="Last month's leftover adds to this month's limit" checked={values.rollover} onChange={(v) => set("rollover", v)} />
      <SwitchRow label="Active" hint="Off pauses alerts for this budget" checked={values.active} onChange={(v) => set("active", v)} />
    </div>
  );
}
