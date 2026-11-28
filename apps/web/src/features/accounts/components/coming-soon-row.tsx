import { ChevronRight, type LucideIcon } from "lucide-react";
import { toast } from "sonner";

/**
 * A door to a feature that isn't built yet (Lent and borrowed, Cash details),
 * kept so the layout matches the old app. Says "Coming soon" when opened.
 */
export function ComingSoonRow({ icon: Icon, color, title, subtitle }: { icon: LucideIcon; color: string; title: string; subtitle: string }) {
  return (
    <button
      type="button"
      onClick={() => toast(`${title} is coming soon.`)}
      className="flex min-h-15 w-full items-center gap-3 rounded-xl bg-card px-5 py-3 text-left ring-1 ring-line2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
    >
      <span className="grid size-10 shrink-0 place-items-center rounded-full text-white" style={{ backgroundColor: `var(--t-row-${color})` }} aria-hidden="true">
        <Icon className="size-5" />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block text-body font-medium">{title}</span>
        <span className="block text-footnote text-ink2">{subtitle}</span>
      </span>
      <span className="rounded-full bg-card2 px-2.5 py-1 text-caption text-ink2">Coming soon</span>
      <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
    </button>
  );
}
