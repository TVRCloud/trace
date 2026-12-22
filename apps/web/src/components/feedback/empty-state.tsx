import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { Card } from "@/components/layout/card";
import { IconTile } from "./icon-tile";

type Props = {
  icon: LucideIcon;
  title: string;
  body: string;
  action?: ReactNode;
  layout?: "stacked" | "inline" | "bare";
  /** The title's heading level: 2 for a page's content (default), 1 when it is the whole page, 3 inside a card. */
  headingLevel?: 1 | 2 | 3;
  role?: "alert" | "status";
};

/**
 * Empty state: what will appear here and how to make it appear, with at most one action (design.md, States).
 * `inline` is the compact form for inside a panel: icon, text and action in one row, wrapping on a phone. `bare` sits
 * directly in a panel with no box of its own: icon, title, line and action centred in a column.
 */
export function EmptyState({ icon, title, body, action, layout = "stacked", headingLevel, role }: Props) {
  if (layout === "bare") {
    const Heading = `h${headingLevel ?? 3}` as "h3";
    return (
      <div role={role} className="flex flex-col items-center gap-1.5 px-2 py-5 text-center">
        <IconTile icon={icon} />
        <Heading className="text-headline">{title}</Heading>
        <p className="max-w-[40ch] text-body-sm text-ink2">{body}</p>
        {action ? <div className="mt-2.5">{action}</div> : null}
      </div>
    );
  }
  if (layout === "inline") {
    const Heading = `h${headingLevel ?? 3}` as "h3";
    return (
      <div role={role} className="flex flex-wrap items-center gap-x-4 gap-y-3 rounded-md bg-card2 p-4">
        <IconTile icon={icon} size="inline" />
        <div className="min-w-0 flex-1 basis-56">
          <Heading className="text-headline">{title}</Heading>
          <p className="text-body-sm text-ink2">{body}</p>
        </div>
        {action}
      </div>
    );
  }
  const Heading = `h${headingLevel ?? 2}` as "h2";
  return (
    <Card padding="none" role={role} className="flex flex-col items-center gap-2 px-6 py-[clamp(2rem,6vw,3.5rem)] text-center">
      <IconTile icon={icon} />
      <Heading className={headingLevel === 1 ? "text-title2" : "text-title3"}>{title}</Heading>
      <p className="max-w-[44ch] text-body-sm text-ink2">{body}</p>
      {action ? <div className="mt-3">{action}</div> : null}
    </Card>
  );
}
