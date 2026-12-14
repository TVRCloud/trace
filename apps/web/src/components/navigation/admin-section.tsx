import { Link } from "@tanstack/react-router";
import { ChevronRight, ShieldCheck } from "lucide-react";
import { useEffect, useId, useState } from "react";
import { SidebarMenu, SidebarMenuButton, SidebarMenuItem, SidebarMenuSub, SidebarMenuSubButton, SidebarMenuSubItem, useSidebar } from "@/components/ui/sidebar";
import { cn } from "@/lib/utils";
import { type NavGroup, isNavActive } from "./nav-items";
import { GroupBreak } from "./sidebar-group";
import { RailFlyout } from "./rail-flyout";
import { ROW_CLASS, RowIcon, RowLabel } from "./sidebar-row";
import type { FlyoutController } from "./use-flyout-controller";

const STORAGE_KEY = "trace.sidebar.admin";

/** Open on an admin route; otherwise what the person last chose (kept in localStorage), closed by default. */
function useAdminOpen(onAdminRoute: boolean) {
  const [open, setOpen] = useState(() => {
    try {
      const saved = window.localStorage.getItem(STORAGE_KEY);
      return saved === null ? onAdminRoute : saved === "open" || onAdminRoute;
    } catch {
      return onAdminRoute;
    }
  });
  // Arriving on an admin page opens the section so the current page is visible.
  useEffect(() => {
    if (onAdminRoute) setOpen(true);
  }, [onAdminRoute]);
  const toggle = () =>
    setOpen((was) => {
      try {
        window.localStorage.setItem(STORAGE_KEY, was ? "closed" : "open");
      } catch {
        // Private mode: the choice just isn't remembered.
      }
      return !was;
    });
  return [open, toggle] as const;
}

/**
 * Admin, one section for admins: expanded it is a row with a chevron that folds the six pages open as sub-rows;
 * on the rail it is a single shield icon whose flyout of the pages opens on hover, click or keyboard. Both mark the current admin page.
 */
export function AdminSection({ group, pathname, flyout }: { group: NavGroup; pathname: string; flyout: FlyoutController }) {
  const { state, isMobile } = useSidebar();
  const onAdminRoute = pathname === "/admin" || pathname.startsWith("/admin/");
  const [open, toggle] = useAdminOpen(onAdminRoute);
  const listId = useId();
  const rail = !isMobile && state === "collapsed";
  // Expanding the sidebar closes a flyout still open, so it can't reappear on the next collapse.
  const { closeNow } = flyout;
  useEffect(() => {
    if (!rail) closeNow();
  }, [rail, closeNow]);
  const icon = (
    <RowIcon>
      <ShieldCheck className={cn(onAdminRoute && "text-hero-home-today")} strokeWidth={onAdminRoute ? 2.2 : 1.9} aria-hidden="true" />
    </RowIcon>
  );
  const railButton = (
    <SidebarMenuButton isActive={onAdminRoute || flyout.openId === "admin"} aria-label="Admin pages" aria-haspopup="menu" aria-expanded={flyout.openId === "admin"} className={ROW_CLASS} {...flyout.anchorProps("admin")}>
      {icon}
    </SidebarMenuButton>
  );
  return (
    <section aria-label="Admin">
      <GroupBreak />
      <SidebarMenu className="gap-0.5">
        <SidebarMenuItem>
          {rail ? (
            <RailFlyout id="admin" label="Admin" items={group.items} pathname={pathname} controller={flyout}>
              {railButton}
            </RailFlyout>
          ) : (
            <SidebarMenuButton isActive={onAdminRoute && !open} aria-expanded={open} aria-controls={open ? listId : undefined} onClick={toggle} className={ROW_CLASS}>
              {icon}
              <RowLabel>
                <span>Admin</span>
                <ChevronRight className={cn("size-4! text-ink3 transition-transform", open && "rotate-90")} aria-hidden="true" />
              </RowLabel>
            </SidebarMenuButton>
          )}
          {open && !rail ? (
            <SidebarMenuSub id={listId} className="mt-0.5 mr-0 ml-[1.125rem] gap-0.5 border-line2 px-2">
              {group.items.map((item) => {
                const active = isNavActive(pathname, item, group.items);
                return (
                  <SidebarMenuSubItem key={item.to}>
                    <SidebarMenuSubButton asChild isActive={active} className="h-8 rounded-full px-3 text-body-sm font-medium text-ink2 transition-colors hover:bg-card2/70 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 data-active:bg-card2 data-active:font-semibold data-active:text-ink">
                      <Link to={item.to} aria-current={active ? "page" : undefined}>
                        <span>{item.label}</span>
                      </Link>
                    </SidebarMenuSubButton>
                  </SidebarMenuSubItem>
                );
              })}
            </SidebarMenuSub>
          ) : null}
        </SidebarMenuItem>
      </SidebarMenu>
    </section>
  );
}
