import { useId } from "react";
import { Switch } from "@/components/ui/switch";

/** A label (and an optional hint) with an on/off `Switch` at the end. */
export function SwitchRow({ label, hint, checked, onChange, disabled }: { label: string; hint?: string; checked: boolean; onChange: (on: boolean) => void; disabled?: boolean }) {
  const id = useId();
  return (
    <div className="flex min-h-11 items-center justify-between gap-4">
      <div className="min-w-0">
        <p id={`${id}-label`} className="text-subhead font-medium">
          {label}
        </p>
        {hint ? (
          <p id={`${id}-hint`} className="text-footnote text-ink2">
            {hint}
          </p>
        ) : null}
      </div>
      <Switch checked={checked} onCheckedChange={onChange} disabled={disabled} aria-labelledby={`${id}-label`} aria-describedby={hint ? `${id}-hint` : undefined} />
    </div>
  );
}
