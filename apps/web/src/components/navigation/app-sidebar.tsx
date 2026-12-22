import { useRouterState } from "@tanstack/react-router";
import { useEffect } from "react";
import { ChevronsUpDown, Plus, Search } from "lucide-react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import { Sidebar, SidebarContent, SidebarFooter, SidebarHeader, SidebarMenu, SidebarMenuButton, SidebarMenuItem, useSidebar } from "@/components/ui/sidebar";
import { AdminSection } from "./admin-section";
import { navGroups } from "./nav-items";
import { SidebarBills } from "./sidebar-bills";
import { SidebarGroupSection } from "./sidebar-group";
import { SidebarBrand } from "./sidebar-brand";
import { SidebarReviewCard } from "./sidebar-review-card";
import { ROW_CLASS, RowIcon, RowLabel } from "./sidebar-row";
import { SidebarThemeSwitch } from "./sidebar-theme-switch";
import { searchShortcut } from "@/utils/shortcut";
import { useFlyoutController } from "./use-flyout-controller";
import { UserMenuTrigger } from "./user-menu-trigger";

/**
 * The signed-in sidebar (design.md, App shell, Home redesign): a floating panel inset from the window with the Trace
 * mark and the collapse button on top, then the groups (Menu, More, Account, and one collapsible Admin section for
 * admins), Upcoming bills, the "payments to check" card, the Light / Dark switch and, at the very foot, the account
 * row (it opens the account menu: Settings, theme, sign out). It collapses to a slim rail of round icon buttons with
 * every icon on the same spot (⌘B, the top-row button, a cookie remembers it, narrow windows start collapsed); on
 * phones it is a sheet opened from the page header. New entry and Search sit under the brand on every page.
 */
export function AppSidebar() {
  const { user, openNewEntry, openSearch, reviewCount, adminPermissions, isAdmin } = useShell();
  const shortcut = searchShortcut();
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const groups = navGroups(isAdmin, adminPermissions);
  const items = groups.flatMap((g) => g.items);
  const { setOpenMobile } = useSidebar();
  // One flyout at a time on the rail; hovering any plain row closes it at once.
  const flyout = useFlyoutController();
  // On a phone the sheet closes when a page opens.
  useEffect(() => setOpenMobile(false), [pathname, setOpenMobile]);
  return (
    <Sidebar variant="floating" collapsible="icon">
      <SidebarHeader className="px-[0.875rem] pt-[0.875rem] pb-1">
        <SidebarBrand />
        <SidebarMenu>
          <SidebarMenuItem>
            <SidebarMenuButton
              onClick={() => {
                setOpenMobile(false);
                openNewEntry();
              }}
              tooltip="New entry"
              onMouseEnter={flyout.closeNow}
              className={`${ROW_CLASS} bg-gradient-to-br from-ember-start to-ember-end font-bold text-on-hero hover:text-on-hero active:text-on-hero`}
            >
              <RowIcon>
                <Plus strokeWidth={2.5} aria-hidden="true" />
              </RowIcon>
              <RowLabel>
                <span>New entry</span>
              </RowLabel>
            </SidebarMenuButton>
          </SidebarMenuItem>
          <SidebarMenuItem className="mt-0.5">
            <SidebarMenuButton
              onClick={() => {
                setOpenMobile(false);
                openSearch();
              }}
              tooltip={`Search (${shortcut})`}
              onMouseEnter={flyout.closeNow}
              aria-keyshortcuts="Meta+K Control+K"
              className={`${ROW_CLASS} bg-well ring-1 ring-line2 group-data-[collapsible=icon]:bg-transparent group-data-[collapsible=icon]:ring-0`}
            >
              <RowIcon>
                <Search strokeWidth={1.9} aria-hidden="true" />
              </RowIcon>
              <RowLabel>
                <span>Search</span>
                <span className="text-caption2 text-ink3">{shortcut}</span>
              </RowLabel>
            </SidebarMenuButton>
          </SidebarMenuItem>
        </SidebarMenu>
      </SidebarHeader>
      <SidebarContent className="px-[0.875rem] pb-2 group-data-[collapsible=icon]:overflow-y-auto">
        {groups.map((group, i) =>
          group.id === "admin" ? (
            <AdminSection key={group.id} group={group} pathname={pathname} flyout={flyout} />
          ) : (
            <SidebarGroupSection key={group.id} group={group} first={i === 0} items={items} pathname={pathname} reviewCount={reviewCount} onRailHover={flyout.closeNow} />
          ),
        )}
        <SidebarBills />
      </SidebarContent>
      <SidebarFooter className="gap-3 px-[0.875rem] pt-1.5 pb-[0.875rem]">
        <SidebarReviewCard />
        <SidebarThemeSwitch />
        <SidebarMenu>
          <SidebarMenuItem>
            <UserMenuTrigger
              side="right"
              align="end"
              trigger={
                <SidebarMenuButton
                  tooltip={user.name || "Account"}
                  onMouseEnter={flyout.closeNow}
                  aria-label={`Account menu: ${user.name || user.email}. Settings, theme, sign out`}
                  className={`${ROW_CLASS} data-[state=open]:bg-card2`}
                >
                  <RowIcon>
                    <UserAvatar name={user.name} className="size-8 text-footnote" />
                  </RowIcon>
                  <RowLabel>
                    <span className="grid min-w-0 text-left leading-tight">
                      <span className="truncate text-body-sm font-medium text-ink">{user.name || "Account"}</span>
                      <span className="truncate text-caption2 font-normal text-ink3">{user.email}</span>
                    </span>
                    <ChevronsUpDown className="size-4! shrink-0 text-ink3" aria-hidden="true" />
                  </RowLabel>
                </SidebarMenuButton>
              }
            />
          </SidebarMenuItem>
        </SidebarMenu>
      </SidebarFooter>
    </Sidebar>
  );
}
