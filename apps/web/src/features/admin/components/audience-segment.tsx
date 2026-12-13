import { type ReactNode } from "react";
import { cn } from "@/lib/utils";
import type { Audience } from "../utils/announcement";

/** One option of the audience control: a real radio (so arrow keys work) drawn as a pill. */
export function AudienceSegment({ value, current, onChange, name, children }: { value: Audience; current: Audience; onChange: (v: Audience) => void; name: string; children: ReactNode }) {
  return (
    <label
      className={cn(
        "flex min-h-11 flex-1 cursor-pointer items-center justify-center rounded-full px-4 text-subhead text-ink2 transition-colors has-focus-visible:ring-3 has-focus-visible:ring-ring/40",
        value === current ? "bg-card font-semibold text-ink shadow-sm ring-1 ring-line2" : "hover:text-ink",
      )}
    >
      <input type="radio" name={name} value={value} checked={value === current} onChange={() => onChange(value)} className="sr-only" />
      {children}
    </label>
  );
}
