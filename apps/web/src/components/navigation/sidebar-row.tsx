import { Link } from "@tanstack/react-router";
import { SidebarMenuButton, SidebarMenuItem } from "@/components/ui/sidebar";
import { cn } from "@/lib/utils";
import type { NavItem } from "./nav-items";

/** One pill row of the sidebar: a 2.25rem tall row, a fixed 2.25rem icon column (1.125rem icon), a one-line label, an optional count. In the rail it is a 2.25rem round icon button with a tooltip. */
export const ROW_CLASS =
  "h-9 gap-0 rounded-full p-0 pr-3 text-body-sm font-medium text-ink2 hover:bg-card2/70 hover:text-ink active:bg-card2 data-active:bg-card2 data-active:font-semibold data-active:text-ink transition-colors group-data-[collapsible=icon]:mx-auto group-data-[collapsible=icon]:size-9! group-data-[collapsible=icon]:p-0! focus-visible:ring-3 focus-visible:ring-ring/40 [&_svg]:size-[1.125rem]";

export function RowIcon({ children, className }: { children: React.ReactNode; className?: string }) {
  return <span className={cn("relative grid size-9 shrink-0 place-items-center", className)}>{children}</span>;
}

export function SidebarRow({ item, active, count }: { item: NavItem; active: boolean; count?: number }) {
  const shown = count ? Math.min(count, 99) : 0;
  return (
    <SidebarMenuItem>
      <SidebarMenuButton asChild isActive={active} tooltip={shown ? `${item.label}, ${shown} to review` : item.label} className={ROW_CLASS}>
        <Link to={item.to} aria-current={active ? "page" : undefined}>
          <RowIcon>
            <item.icon className={cn(active && "text-hero-home-today")} strokeWidth={active ? 2.2 : 1.9} aria-hidden="true" />
            {shown ? <span className="absolute top-1.5 right-1.5 hidden size-2 rounded-full bg-hero ring-2 ring-sidebar group-data-[collapsible=icon]:block" aria-hidden="true" /> : null}
          </RowIcon>
          <span className="flex min-w-0 flex-1 items-center justify-between gap-2">
            <span className="truncate">{item.label}</span>
            {shown ? (
              <span className="tabular grid h-[1.125rem] min-w-[1.125rem] place-items-center rounded-full bg-hero px-1.5 text-caption2 leading-none font-semibold text-on-hero" aria-label={`${shown} to review`}>
                {shown}
              </span>
            ) : null}
          </span>
        </Link>
      </SidebarMenuButton>
    </SidebarMenuItem>
  );
}
