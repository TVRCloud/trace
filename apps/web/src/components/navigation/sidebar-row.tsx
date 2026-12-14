import { Link } from "@tanstack/react-router";
import { SidebarMenuButton, SidebarMenuItem } from "@/components/ui/sidebar";
import { cn } from "@/lib/utils";
import type { NavItem } from "./nav-items";

/** One pill row of the sidebar: a 2.75rem icon slot, the label, an optional count. In the rail it is a 2.75rem round icon button with a tooltip. */
export const ROW_CLASS =
  "h-11 gap-0 rounded-full p-0 pr-4 text-body-sm font-medium text-ink2 hover:bg-card2/70 hover:text-ink active:bg-card2 data-active:bg-card2 data-active:font-semibold data-active:text-ink group-data-[collapsible=icon]:size-11! group-data-[collapsible=icon]:p-0! [&_svg]:size-[1.375rem]";

export function RowIcon({ children, className }: { children: React.ReactNode; className?: string }) {
  return <span className={cn("relative grid size-11 shrink-0 place-items-center", className)}>{children}</span>;
}

export function SidebarRow({ item, active, count }: { item: NavItem; active: boolean; count?: number }) {
  const shown = count ? Math.min(count, 99) : 0;
  return (
    <SidebarMenuItem>
      <SidebarMenuButton asChild isActive={active} tooltip={shown ? `${item.label}, ${shown} to review` : item.label} className={ROW_CLASS}>
        <Link to={item.to} aria-current={active ? "page" : undefined}>
          <RowIcon>
            <item.icon className={cn(active && "text-hero-home-today")} strokeWidth={active ? 2.2 : 1.9} aria-hidden="true" />
            {shown ? <span className="absolute top-2 right-2 hidden size-2 rounded-full bg-hero ring-2 ring-sidebar group-data-[collapsible=icon]:block" aria-hidden="true" /> : null}
          </RowIcon>
          <span className="flex min-w-0 flex-1 items-center justify-between gap-2">
            <span className="truncate">{item.label}</span>
            {shown ? (
              <span className="tabular grid h-5 min-w-5 place-items-center rounded-full bg-hero px-1.5 text-caption2 leading-none font-semibold text-on-hero" aria-label={`${shown} to review`}>
                {shown}
              </span>
            ) : null}
          </span>
        </Link>
      </SidebarMenuButton>
    </SidebarMenuItem>
  );
}
