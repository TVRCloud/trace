import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { Card } from "@/components/layout/card";

type Props = { icon: LucideIcon; title: string; body: string; action?: ReactNode; layout?: "stacked" | "inline" };

/**
 * Empty state: what will appear here and how to make it appear, with at most one action (design.md, States).
 * `inline` is the compact form for inside a panel: icon, text and action in one row, wrapping on a phone.
 */
export function EmptyState({ icon: Icon, title, body, action, layout = "stacked" }: Props) {
  if (layout === "inline") {
    return (
      <div className="flex flex-wrap items-center gap-x-4 gap-y-3 rounded-md bg-card2 p-4">
        <span className="grid size-11 shrink-0 place-items-center rounded-full bg-card text-link" aria-hidden="true">
          <Icon className="size-5" />
        </span>
        <div className="min-w-0 flex-1 basis-56">
          <h3 className="text-headline">{title}</h3>
          <p className="text-body-sm text-ink2">{body}</p>
        </div>
        {action}
      </div>
    );
  }
  return (
    <Card padding="none" className="flex flex-col items-center gap-2 px-6 py-[clamp(2rem,6vw,3.5rem)] text-center">
      <span className="mb-1 grid size-14 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
        <Icon className="size-6" />
      </span>
      <h2 className="text-title3">{title}</h2>
      <p className="max-w-[44ch] text-body-sm text-ink2">{body}</p>
      {action ? <div className="mt-3">{action}</div> : null}
    </Card>
  );
}
