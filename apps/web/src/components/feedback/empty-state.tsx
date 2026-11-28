import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";

/** Empty state: what will appear here and how to make it appear, with at most one action (design.md, States). */
export function EmptyState({ icon: Icon, title, body, action }: { icon: LucideIcon; title: string; body: string; action?: ReactNode }) {
  return (
    <section className="flex flex-col items-center gap-2 rounded-xl bg-card px-6 py-[clamp(2rem,6vw,3.5rem)] text-center ring-1 ring-line2">
      <span className="mb-1 grid size-14 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
        <Icon className="size-6" />
      </span>
      <h2 className="text-title3">{title}</h2>
      <p className="max-w-[44ch] text-body-sm text-ink2">{body}</p>
      {action ? <div className="mt-3">{action}</div> : null}
    </section>
  );
}
