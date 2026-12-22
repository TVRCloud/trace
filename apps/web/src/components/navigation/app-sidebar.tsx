import { useRouterState } from "@tanstack/react-router";
import { useEffect } from "react";
import { useShell } from "@/components/layout/shell-context";
import { Sidebar, SidebarContent, SidebarFooter, SidebarHeader, useSidebar } from "@/components/ui/sidebar";
import { sidebarGroups } from "./nav-items";
import { SidebarBills } from "./sidebar-bills";
import { SidebarGroupSection } from "./sidebar-group";
import { SidebarBrand } from "./sidebar-brand";
import { SidebarReviewCard } from "./sidebar-review-card";

/**
 * The signed-in sidebar (design.md, App shell, Home redesign), as the approved mockup: a floating panel inset from the
 * window with the Trace mark and the collapse button on top, then Menu (Home, Transactions with the review count, Plan,
 * Accounts, Cards, Budgets, Trends) and Account (Notifications, Settings), Upcoming bills ("See all" opens Bills), the
 * "payments to check" card (opens Review). The sidebar ends there: theme and the account (Settings, Admin for admins,
 * sign out) live in the account menu of every page header, not in the sidebar. It collapses
 * to a slim rail of round icon buttons with tooltips (⌘B, the top-row button, a cookie remembers it, narrow windows
 * start collapsed); on phones it is a sheet opened from the page header. New entry and Search live in the headers,
 * ⌘K and the bottom bar, not here.
 */
export function AppSidebar() {
  const { reviewCount } = useShell();
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const groups = sidebarGroups();
  const items = groups.flatMap((g) => g.items);
  const { setOpenMobile } = useSidebar();
  // On a phone the sheet closes when a page opens.
  useEffect(() => setOpenMobile(false), [pathname, setOpenMobile]);
  return (
    <Sidebar variant="floating" collapsible="icon">
      <SidebarHeader className="px-[0.875rem] pt-[0.875rem] pb-1">
        <SidebarBrand />
      </SidebarHeader>
      <SidebarContent className="px-[0.875rem] pb-2 group-data-[collapsible=icon]:overflow-y-auto">
        {groups.map((group, i) => (
          <SidebarGroupSection key={group.id} group={group} first={i === 0} items={items} pathname={pathname} reviewCount={reviewCount} />
        ))}
        <SidebarBills />
      </SidebarContent>
      <SidebarFooter className="gap-3 px-[0.875rem] pt-1.5 pb-[0.875rem]">
        <SidebarReviewCard />
            </SidebarFooter>
    </Sidebar>
  );
}
