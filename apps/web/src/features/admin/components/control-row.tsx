import { APP_CONTROLS, type AppControlKey } from "@trace/shared/app-config";
import { Segmented } from "@/components/ui/segmented";
import { labelForValue } from "../utils/describe-audit";

const when = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

/**
 * One app control: what it does, its current value, the options as a segmented choice, and who last changed it. A
 * choice that affects every user is marked, and asks first (the page opens the confirm).
 */
export function ControlRow({
  controlKey,
  current,
  changedAt,
  changedBy,
  disabled,
  onChoose,
}: {
  controlKey: AppControlKey;
  current: unknown;
  changedAt: number | null;
  changedBy: string | null;
  disabled: boolean;
  onChoose: (value: unknown) => void;
}) {
  const control = APP_CONTROLS[controlKey];
  const risky = "confirm" in control ? control.confirm : undefined;
  return (
    <div className="grid gap-4 px-5 py-4 sm:grid-cols-[minmax(0,1fr)_auto] sm:items-center sm:gap-8">
      <div className="min-w-0">
        <h2 id={`control-${controlKey}`} className="text-headline">
          {control.label}
        </h2>
        <p className="mt-1 max-w-xl text-footnote text-ink2">{control.description}</p>
        {risky ? <p className="mt-2 max-w-xl text-footnote text-ink2">Choosing “{labelForValue(controlKey, risky.value)}” asks you to confirm first, because it affects every user.</p> : null}
        <p className="mt-2 text-caption text-ink3">
          {changedAt ? `Changed ${when.format(changedAt)}${changedBy ? ` by ${changedBy}` : ""}` : `Never changed. Using the default, ${labelForValue(controlKey, control.default)}.`}
        </p>
      </div>
      <Segmented
        instant
        label={control.label}
        value={String(current)}
        options={control.options.map((o) => ({ value: String(o.value), label: o.label }))}
        disabled={disabled}
        onChange={(v) => {
          const option = control.options.find((o) => String(o.value) === v);
          if (option && current !== option.value) onChoose(option.value);
        }}
      />
    </div>
  );
}
