import { Link, useRouterState } from "@tanstack/react-router";
import { useEffect } from "react";
import { ChevronsUpDown, PanelLeftClose, PanelLeftOpen, Plus, Search } from "lucide-react";
import { BrandMark } from "@/components/brand/brand-mark";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import { Sidebar, SidebarContent, SidebarFooter, SidebarHeader, SidebarMenu, SidebarMenuButton, SidebarMenuItem, useSidebar } from "@/components/ui/sidebar";
import { type NavGroup, navGroups, isNavActive } from "./nav-items";
import { ROW_CLASS, RowIcon, SidebarRow } from "./sidebar-row";
import { UserMenuTrigger } from "./user-menu-trigger";

function GroupLabel({ children }: { children: string }) {
  return (
    <>
      <p className="px-4 pt-3 pb-1.5 text-caption text-ink3 group-data-[collapsible=icon]:hidden">{children}</p>
      <hr className="mx-3 my-2 hidden border-line2 group-data-[collapsible=icon]:block" aria-hidden="true" />
    </>
  );
}

function Group({ group, all, pathname, reviewCount }: { group: NavGroup; all: readonly NavGroup[]; pathname: string; reviewCount: number }) {
  const items = all.flatMap((g) => g.items);
  return (
    <section aria-label={group.label}>
      <GroupLabel>{group.label}</GroupLabel>
      <SidebarMenu className="gap-0.5">
        {group.items.map((item) => (
          <SidebarRow key={item.to} item={item} active={isNavActive(pathname, item, items)} count={item.badge === "review" ? reviewCount : undefined} />
        ))}
      </SidebarMenu>
    </section>
  );
}

/** Expanded: a small round icon button at the end of the brand row. ⌘B does the same. Not shown in the phone sheet. */
function CollapseButton() {
  const { state, toggleSidebar, isMobile } = useSidebar();
  if (isMobile || state !== "expanded") return null;
  return (
    <Tooltip>
      <TooltipTrigger asChild>
        <button
          type="button"
          onClick={toggleSidebar}
          aria-label="Collapse sidebar"
          aria-keyshortcuts="Meta+B Control+B"
          className="grid size-11 shrink-0 place-items-center rounded-full text-ink3 outline-none hover:bg-card2/70 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 active:bg-card2 [&_svg]:size-[1.375rem]"
        >
          <PanelLeftClose strokeWidth={1.9} aria-hidden="true" />
        </button>
      </TooltipTrigger>
      <TooltipContent side="right">Collapse (⌘B)</TooltipContent>
    </Tooltip>
  );
}

/** Rail: the expand row stays in the footer. */
function ExpandRow() {
  const { state, toggleSidebar, isMobile } = useSidebar();
  if (isMobile || state !== "collapsed") return null;
  return (
    <SidebarMenuItem>
      <SidebarMenuButton onClick={toggleSidebar} tooltip="Expand (⌘B)" aria-keyshortcuts="Meta+B Control+B" className={ROW_CLASS}>
        <RowIcon>
          <PanelLeftOpen strokeWidth={1.9} aria-hidden="true" />
        </RowIcon>
        <span className="sr-only">Expand sidebar</span>
      </SidebarMenuButton>
    </SidebarMenuItem>
  );
}

/**
 * The signed-in sidebar (design.md, App shell): a floating translucent panel inset from the window, pill rows in
 * groups (Money, Planning, Accounts, and Admin for admins), New entry and Search at the top, the account pill at the
 * foot. It collapses to a slim rail of round icon buttons (⌘B, the button, a cookie remembers it, narrow windows
 * start collapsed); on phones it is a sheet opened from the page header.
 */
export function AppSidebar() {
  const { user, openNewEntry, openSearch, reviewCount, adminPermissions, isAdmin } = useShell();
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const groups = navGroups(isAdmin, adminPermissions);
  const { setOpenMobile } = useSidebar();
  // On a phone the sheet closes when a page opens, and before New entry or Search open their own dialogs.
  useEffect(() => setOpenMobile(false), [pathname, setOpenMobile]);
  return (
    <Sidebar variant="floating" collapsible="icon">
      <SidebarHeader className="gap-2 p-[0.625rem] pb-1">
        <div className="flex items-center gap-1">
          <Link to="/overview" aria-label="Trace home" className="flex h-11 min-w-0 flex-1 items-center gap-2.5 rounded-full outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
            <RowIcon>
              <BrandMark className="size-8" />
            </RowIcon>
            <span className="font-display text-title2 text-ink group-data-[collapsible=icon]:hidden">Trace</span>
          </Link>
          <CollapseButton />
        </div>
        <SidebarMenu>
          <SidebarMenuItem>
            <SidebarMenuButton
              onClick={() => {
                setOpenMobile(false);
                openNewEntry();
              }}
              tooltip="New entry"
              className="h-11 justify-center gap-2 rounded-full bg-primary p-0 text-subhead text-primary-foreground hover:bg-primary/88 hover:text-primary-foreground active:bg-primary/80 active:text-primary-foreground group-data-[collapsible=icon]:size-11! group-data-[collapsible=icon]:p-0! [&_svg]:size-5"
            >
              <Plus strokeWidth={2.5} aria-hidden="true" />
              <span className="group-data-[collapsible=icon]:hidden">New entry</span>
            </SidebarMenuButton>
          </SidebarMenuItem>
          <SidebarMenuItem className="mt-1.5">
            <SidebarMenuButton
              onClick={() => {
                setOpenMobile(false);
                openSearch();
              }}
              tooltip="Search (⌘K)"
              aria-keyshortcuts="Meta+K Control+K"
              className={`${ROW_CLASS} bg-background/60 ring-1 ring-line2 group-data-[collapsible=icon]:bg-transparent group-data-[collapsible=icon]:ring-0`}
            >
              <RowIcon>
                <Search strokeWidth={1.9} aria-hidden="true" />
              </RowIcon>
              <span className="flex flex-1 items-center justify-between">
                <span>Search</span>
                <span className="text-caption2 text-ink3">⌘K</span>
              </span>
            </SidebarMenuButton>
          </SidebarMenuItem>
        </SidebarMenu>
      </SidebarHeader>
      <SidebarContent className="px-[0.625rem] pb-2">
        {groups.map((group) => (
          <Group key={group.id} group={group} all={groups} pathname={pathname} reviewCount={reviewCount} />
        ))}
      </SidebarContent>
      <SidebarFooter className="gap-1 border-t border-sidebar-border p-[0.625rem] pt-2 group-data-[collapsible=icon]:border-t-0">
        <SidebarMenu>
          <ExpandRow />
          <SidebarMenuItem>
            <UserMenuTrigger
              side="right"
              align="end"
              trigger={
                <SidebarMenuButton
                  tooltip={user.name || "Account"}
                  aria-label={`Account menu: ${user.name || user.email}. Settings, theme, sign out`}
                  className="h-auto gap-2.5 rounded-full bg-background/60 p-1.5 pr-3 ring-1 ring-line2 data-[state=open]:bg-card2 group-data-[collapsible=icon]:size-11! group-data-[collapsible=icon]:justify-center group-data-[collapsible=icon]:bg-transparent group-data-[collapsible=icon]:p-0! group-data-[collapsible=icon]:ring-0"
                >
                  <UserAvatar name={user.name} className="size-8 text-footnote" />
                  <span className="grid min-w-0 flex-1 text-left leading-tight group-data-[collapsible=icon]:hidden">
                    <span className="truncate text-subhead">{user.name || "Account"}</span>
                    <span className="truncate text-caption2 text-ink2">{user.email}</span>
                  </span>
                  <ChevronsUpDown className="ml-auto size-4 shrink-0 text-ink3 group-data-[collapsible=icon]:hidden" aria-hidden="true" />
                </SidebarMenuButton>
              }
            />
          </SidebarMenuItem>
        </SidebarMenu>
      </SidebarFooter>
    </Sidebar>
  );
}
