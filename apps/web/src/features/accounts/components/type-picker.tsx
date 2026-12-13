import { FieldError } from "@/components/ui/field";
import { ACCOUNT_TYPES, ACCOUNT_TYPE_LABELS, type AccountType } from "@trace/shared/accounts";
import { cn } from "@/lib/utils";
import { ACCOUNT_ICONS } from "@/components/brand/account-icon";

/** Type tiles (old sheet): three across, two on narrow windows. Fixed once the account exists. */
export function TypePicker({ value, onChange, error }: { value: AccountType; onChange: (type: AccountType) => void; error?: string }) {
  return (
    <fieldset>
      <legend className="mb-2 text-subhead">Type</legend>
      <div role="radiogroup" aria-label="Type" aria-invalid={!!error} aria-describedby={error ? "account-type-error" : undefined} className="grid grid-cols-2 gap-2 sm:grid-cols-3">
        {ACCOUNT_TYPES.map((type) => {
          const Icon = ACCOUNT_ICONS[type];
          const selected = value === type;
          return (
            <button
              key={type}
              type="button"
              role="radio"
              aria-checked={selected}
              onClick={() => onChange(type)}
              className={cn(
                "flex min-h-18 flex-col items-start justify-between gap-2 rounded-md bg-card2 p-3 text-left text-footnote font-medium ring-1 ring-transparent outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
                selected ? "ring-link/70 ring-[1.5px]" : "hover:ring-line",
              )}
            >
              <Icon className={cn("size-5", selected ? "text-link" : "text-ink2")} aria-hidden="true" />
              {ACCOUNT_TYPE_LABELS[type]}
            </button>
          );
        })}
      </div>
      {error ? <FieldError id="account-type-error" className="mt-1.5">{error}</FieldError> : null}
    </fieldset>
  );
}
