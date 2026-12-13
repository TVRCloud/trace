import { APP_CONTROLS, type AppControlKey } from "@trace/shared/app-config";
import { Badge } from "@/components/ui/badge";
import { cn } from "@/lib/utils";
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
    <div className="grid gap-4 p-5 lg:grid-cols-[minmax(0,1fr)_minmax(0,22rem)] lg:items-start lg:gap-8">
      <div className="min-w-0">
        <div className="flex flex-wrap items-center gap-2">
          <h2 id={`control-${controlKey}`} className="text-headline">
            {control.label}
          </h2>
          <Badge variant="outline">Now: {labelForValue(controlKey, current)}</Badge>
        </div>
        <p className="mt-1 max-w-[60ch] text-footnote text-ink2">{control.description}</p>
        {risky ? <p className="mt-2 max-w-[60ch] text-footnote text-ink2">Choosing “{labelForValue(controlKey, risky.value)}” asks you to confirm first, because it affects every user.</p> : null}
        <p className="mt-2 text-caption text-ink3">
          {changedAt ? `Changed ${when.format(changedAt)}${changedBy ? ` by ${changedBy}` : ""}` : `Never changed. Using the default, ${labelForValue(controlKey, control.default)}.`}
        </p>
      </div>
      <div role="radiogroup" data-radio-focus aria-labelledby={`control-${controlKey}`} className="grid auto-cols-fr grid-flow-col gap-1 rounded-full bg-card2 p-1">
        {control.options.map((option) => {
          const selected = current === option.value;
          return (
            <button
              key={String(option.value)}
              type="button"
              role="radio"
              aria-checked={selected}
              disabled={disabled}
              onClick={() => !selected && onChoose(option.value)}
              className={cn(
                "min-h-11 rounded-full px-3 text-subhead outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-60",
                selected ? "bg-card font-semibold text-ink shadow-sm ring-1 ring-line2" : "text-ink2 hover:text-ink",
              )}
            >
              {option.label}
            </button>
          );
        })}
      </div>
    </div>
  );
}
