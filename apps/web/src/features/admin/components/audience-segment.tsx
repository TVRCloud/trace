import { cn } from "@/lib/utils";
import type { Audience } from "../utils/announcement";

/** One audience choice as a card: a real radio (so arrow keys work) with a title and a line under it. */
export function AudienceSegment({ value, current, onChange, name, title, hint }: { value: Audience; current: Audience; onChange: (v: Audience) => void; name: string; title: string; hint: string }) {
  const on = value === current;
  return (
    <label
      className={cn(
        "flex min-h-16 cursor-pointer items-start gap-3 rounded-lg p-3.5 ring-1 transition-colors has-focus-visible:ring-3 has-focus-visible:ring-ring/40",
        on ? "bg-card2 ring-ink/30" : "bg-card ring-line2 hover:bg-card2/60",
      )}
    >
      <input type="radio" name={name} value={value} checked={on} onChange={() => onChange(value)} className="mt-1 size-4 shrink-0 accent-primary" />
      <span className="min-w-0">
        <span className="block text-subhead font-semibold">{title}</span>
        <span className="block text-footnote text-ink2">{hint}</span>
      </span>
    </label>
  );
}
