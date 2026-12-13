import { FieldError } from "@/components/ui/field";
import { ACCOUNT_SWATCHES, type AccountColor, type AccountType, accountColor } from "@trace/shared/accounts";
import { Check } from "lucide-react";
import { useState } from "react";
import { Button } from "@/components/ui/button";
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

const NAME_OF = (color: AccountColor) => NAMES[color as keyof typeof NAMES] ?? color;

/**
 * The account's colour, chosen for the person (the first swatch not in use), so it never has to be picked: a
 * collapsed "Colour: swatch, Change" row, and the old app's eight dots once Change is tapped.
 */
export function ColorPicker({ value, type, onChange, error }: { value: AccountColor | null; type: AccountType; onChange: (color: AccountColor) => void; error?: string }) {
  const [open, setOpen] = useState(false);
  const shown = accountColor({ type, color: value });
  // A colour problem opens the swatches, so the group can take the error focus.
  if (!open && !error) {
    return (
      <div className="flex items-center gap-3">
        <span className="text-subhead">Colour</span>
        <span className="size-6 rounded-full" style={{ backgroundColor: `var(--t-row-${shown})` }} role="img" aria-label={NAME_OF(shown)} />
        <Button type="button" variant="ghost" size="sm" className="ml-auto" onClick={() => setOpen(true)}>
          Change
        </Button>
      </div>
    );
  }
  return (
    <fieldset>
      <legend className="mb-2 text-subhead">Colour</legend>
      <div role="radiogroup" aria-label="Colour" aria-invalid={!!error} aria-describedby={error ? "account-color-error" : undefined} className="flex flex-wrap items-center gap-3">
        {ACCOUNT_SWATCHES.map((color) => {
          const selected = value === color;
          return (
            <button
              key={color}
              type="button"
              role="radio"
              aria-checked={selected}
              aria-label={NAMES[color]}
              onClick={() => {
                onChange(color);
                setOpen(false);
              }}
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
      {error ? <FieldError id="account-color-error" className="mt-1.5">{error}</FieldError> : null}
    </fieldset>
  );
}
