import { ChevronDown } from "lucide-react";
import { type ReactNode, useId, useState } from "react";
import { cn } from "@/lib/utils";

/**
 * Fields a person may not need, behind one button ("More details"). The content stays mounted (hidden) while
 * closed, so nothing typed is lost. `forceOpen` opens it and keeps it open (a hidden field has an error);
 * `note` is the line under the label while closed.
 */
export function Disclosure({ label, note, defaultOpen = false, forceOpen = false, children }: { label: string; note?: string; defaultOpen?: boolean; forceOpen?: boolean; children: ReactNode }) {
  const [open, setOpen] = useState(defaultOpen || forceOpen);
  // Set during render, so the fields are visible before an effect tries to focus the one with the error.
  if (forceOpen && !open) setOpen(true);
  const id = useId();
  const noted = !open && note;
  return (
    <div className="flex flex-col gap-4">
      <button
        type="button"
        aria-expanded={open}
        aria-controls={id}
        aria-describedby={noted ? `${id}-note` : undefined}
        aria-labelledby={`${id}-label`}
        onClick={() => setOpen((o) => !o)}
        className="-mx-2 flex min-h-11 items-center gap-3 rounded-md px-2 py-1.5 text-left outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <span className="min-w-0 flex-1">
          <span id={`${id}-label`} className="block text-subhead">
            {label}
          </span>
          {noted ? (
            <span id={`${id}-note`} className="block text-footnote text-ink2">
              {note}
            </span>
          ) : null}
        </span>
        <ChevronDown className={cn("size-4.5 shrink-0 text-ink2 transition-transform", open && "rotate-180")} aria-hidden="true" />
      </button>
      <div id={id} hidden={!open} className="flex flex-col gap-6">
        {children}
      </div>
    </div>
  );
}
