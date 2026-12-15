import type { ReactNode } from "react";
import { CommandGroup, CommandItem } from "@/components/ui/command";
import { cn } from "@/lib/utils";

const GROUP_CLASS = "[&_[cmdk-group-heading]]:px-3 [&_[cmdk-group-heading]]:py-1.5 [&_[cmdk-group-heading]]:text-footnote [&_[cmdk-group-heading]]:text-ink3";

/** A group with the palette's heading style. */
export function PaletteGroup({ heading, children }: { heading: string; children: ReactNode }) {
  return (
    <CommandGroup heading={heading} className={GROUP_CLASS}>
      {children}
    </CommandGroup>
  );
}

/**
 * One row: icon, label, a quiet hint and an optional figure at the end. `id` is the row's unique value (the palette
 * filters by itself, so cmdk's own matching is off).
 */
export function PaletteItem({ id, icon, label, hint, trailing, onSelect }: { id: string; icon: ReactNode; label: string; hint?: string; trailing?: string; onSelect: () => void }) {
  return (
    <CommandItem value={id} onSelect={onSelect}>
      <span className="grid size-5 shrink-0 place-items-center text-ink2 [&_svg]:size-5" aria-hidden="true">
        {icon}
      </span>
      <span className="min-w-0 flex-1 truncate">{label}</span>
      {hint ? <span className={cn("truncate text-footnote text-ink3", trailing && "shrink-0")}>{hint}</span> : null}
      {trailing ? <span className="shrink-0 text-body-sm tabular-nums text-ink2">{trailing}</span> : null}
    </CommandItem>
  );
}

/** A quiet, non-selectable line (Searching…, an error). */
export function PaletteNote({ children }: { children: ReactNode }) {
  return (
    <p role="status" className="px-3 py-3 text-footnote text-ink3">
      {children}
    </p>
  );
}
