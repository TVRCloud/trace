import { cn } from "@/lib/utils";

/** "Add it by itself when due": an on/off switch with a one-line explanation. */
export function RecurringAutoSwitch({ checked, onChange }: { checked: boolean; onChange: (on: boolean) => void }) {
  return (
    <div className="flex items-start gap-3 rounded-lg bg-card2 p-4">
      <div className="min-w-0 flex-1">
        <span id="rc-auto-label" className="block text-body">
          Add it by itself when due
        </span>
        <p id="rc-auto-hint" className="text-footnote text-ink2">
          {checked ? "Trace adds it on the due date. You can still skip one." : "Off: it shows as due and waits for you to tap Add."}
        </p>
      </div>
      <button
        type="button"
        role="switch"
        aria-checked={checked}
        aria-labelledby="rc-auto-label"
        aria-describedby="rc-auto-hint"
        onClick={() => onChange(!checked)}
        className={cn(
          "relative h-7 w-12 shrink-0 rounded-full outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
          checked ? "bg-primary" : "bg-line2",
        )}
      >
        <span className={cn("absolute top-0.5 left-0.5 size-6 rounded-full bg-card shadow transition-transform", checked && "translate-x-5")} />
      </button>
    </div>
  );
}
