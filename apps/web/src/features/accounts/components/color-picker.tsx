import { ACCOUNT_SWATCHES, type AccountColor } from "@trace/shared/accounts";
import { Check } from "lucide-react";
import { cn } from "@/lib/utils";

const NAMES: Record<(typeof ACCOUNT_SWATCHES)[number], string> = {
  blue: "Blue",
  green: "Green",
  indigo: "Indigo",
  teal: "Teal",
  amber: "Orange",
  red: "Red",
  purple: "Purple",
  pink: "Pink",
};

/** The old app's eight colour dots; tapping the chosen one again goes back to the type's colour. */
export function ColorPicker({ value, onChange }: { value: AccountColor | null; onChange: (color: AccountColor | null) => void }) {
  return (
    <fieldset>
      <legend className="mb-2 text-subhead">Colour</legend>
      <div role="radiogroup" aria-label="Colour" className="flex flex-wrap items-center gap-3">
        {ACCOUNT_SWATCHES.map((color) => {
          const selected = value === color;
          return (
            <button
              key={color}
              type="button"
              role="radio"
              aria-checked={selected}
              aria-label={NAMES[color]}
              onClick={() => onChange(selected ? null : color)}
              className={cn(
                "grid place-items-center rounded-full text-white outline-none transition-[width,height] focus-visible:ring-3 focus-visible:ring-ring/40",
                selected ? "size-10 ring-2 ring-ink/80 ring-offset-2 ring-offset-popover" : "size-8",
              )}
              style={{ backgroundColor: `var(--t-row-${color})` }}
            >
              {selected ? <Check className="size-4" strokeWidth={3} aria-hidden="true" /> : null}
            </button>
          );
        })}
      </div>
    </fieldset>
  );
}
