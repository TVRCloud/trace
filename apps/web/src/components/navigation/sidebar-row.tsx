import { Link } from "@tanstack/react-router";
import { SidebarMenuButton, SidebarMenuItem } from "@/components/ui/sidebar";
import { cn } from "@/lib/utils";
import type { NavItem } from "./nav-items";

/**
 * One pill row of the sidebar: 2.25rem tall, a fixed 2.25rem icon slot (1.125rem icon), then the label. The sidebar
 * keeps a constant 0.875rem inset in both states, so the slot is centred 2rem from the panel's edge expanded or on
 * the rail, and the row is exactly the round 2.25rem button when the panel narrows (the label is clipped, never wrapped).
 */
export const ROW_CLASS =
  "h-9 gap-0 rounded-control p-0 text-subhead font-semibold text-ink3 hover:bg-card2/60 hover:text-ink active:bg-card2 data-active:bg-well data-active:text-ink data-active:ring-1 data-active:ring-line2 group-data-[collapsible=icon]:rounded-full focus-visible:ring-3 focus-visible:ring-ring/40 [&_svg]:size-[1.125rem]";

export function RowIcon({ children, className }: { children: React.ReactNode; className?: string }) {
  return <span className={cn("relative grid size-9 shrink-0 place-items-center", className)}>{children}</span>;
}

/** The text part of a row: one line, clipped by the row, fading out as the panel narrows to the rail. */
export function RowLabel({ children, className }: { children: React.ReactNode; className?: string }) {
  return <span className={cn("flex min-w-0 flex-1 items-center justify-between gap-2 overflow-hidden pr-3 whitespace-nowrap transition-opacity duration-200 ease-settle group-data-[collapsible=icon]:opacity-0 motion-reduce:transition-none", className)}>{children}</span>;
}

export function SidebarRow({ item, active, count }: { item: NavItem; active: boolean; count?: number }) {
  const shown = count ? Math.min(count, 99) : 0;
  return (
    <SidebarMenuItem>
      <SidebarMenuButton asChild isActive={active} tooltip={shown ? `${item.label}, ${shown} to review` : item.label} className={ROW_CLASS}>
        <Link to={item.to} hash={item.hash} aria-current={active ? "page" : undefined}>
          <RowIcon>
            <item.icon className={cn(active && "text-link")} strokeWidth={2} aria-hidden="true" />
            {shown ? <span className="absolute top-1.5 right-1.5 hidden size-2 rounded-full bg-hero ring-2 ring-sidebar group-data-[collapsible=icon]:block" aria-hidden="true" /> : null}
          </RowIcon>
          <RowLabel>
            <span>{item.label}</span>
            {shown ? (
              <span aria-hidden="true" className="tabular grid h-[1.125rem] min-w-[1.125rem] place-items-center rounded-full bg-hero px-2 text-caption2 leading-none font-bold text-on-hero">
                {shown}
              </span>
            ) : null}
            {shown ? <span className="sr-only">{shown} to review</span> : null}
          </RowLabel>
        </Link>
      </SidebarMenuButton>
    </SidebarMenuItem>
  );
}
