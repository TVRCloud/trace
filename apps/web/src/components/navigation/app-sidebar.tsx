import { Link, useRouterState } from "@tanstack/react-router";
import { ChevronsUpDown, Plus } from "lucide-react";
import { BrandLockup, BrandMark } from "@/components/brand/brand-mark";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarGroup,
  SidebarGroupContent,
  SidebarGroupLabel,
  SidebarHeader,
  SidebarMenu,
  SidebarMenuBadge,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarRail,
} from "@/components/ui/sidebar";
import { isAdminRole } from "@trace/shared/admin";
import { ADMIN_ITEMS, type NavItem, TAB_ITEMS, TOOL_ITEMS } from "./nav-items";
import { UserMenuTrigger } from "./user-menu-trigger";

function NavGroup({ label, items, badges }: { label: string; items: readonly NavItem[]; badges?: Partial<Record<string, number>> }) {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  return (
    <SidebarGroup>
      <SidebarGroupLabel className="text-caption text-ink3">{label}</SidebarGroupLabel>
      <SidebarGroupContent>
        <SidebarMenu>
          {items.map((item) => {
            const active = pathname === item.to || (!item.exact && pathname.startsWith(`${item.to}/`));
            const badge = badges?.[item.to];
            return (
              <SidebarMenuItem key={item.to}>
                <SidebarMenuButton asChild isActive={active} tooltip={item.label} className="h-10 rounded-full px-3 text-body-sm data-[active=true]:font-semibold">
                  <Link to={item.to}>
                    <item.icon className={active ? "stroke-[2.4]" : "stroke-[1.9]"} />
                    <span>{item.label}</span>
                  </Link>
                </SidebarMenuButton>
                {badge ? <SidebarMenuBadge className="rounded-full bg-expense text-caption2 text-white">{badge}</SidebarMenuBadge> : null}
              </SidebarMenuItem>
            );
          })}
        </SidebarMenu>
      </SidebarGroupContent>
    </SidebarGroup>
  );
}

/**
 * Desktop navigation (1024 px and up): a floating sidebar in the Graphite
 * look that collapses to icons (⌘B). The same destinations as the phone tab
 * bar, plus Review and Plan; New entry at the top, the account menu at the foot.
 */
export function AppSidebar() {
  const { user, openNewEntry, reviewCount } = useShell();
  return (
    <Sidebar variant="floating" collapsible="icon">
      <SidebarHeader className="gap-3 p-3">
        <Link to="/overview" aria-label="Trace home" className="flex h-10 items-center rounded-md px-1 outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
          <BrandLockup className="group-data-[collapsible=icon]:hidden" />
          <BrandMark className="hidden size-8 group-data-[collapsible=icon]:block" />
        </Link>
        <SidebarMenu>
          <SidebarMenuItem>
            <SidebarMenuButton
              onClick={() => openNewEntry()}
              tooltip="New entry"
              className="h-10 justify-center rounded-full bg-primary text-subhead text-primary-foreground hover:bg-primary/88 hover:text-primary-foreground active:bg-primary/80 active:text-primary-foreground"
            >
              <Plus className="stroke-[2.4]" />
              <span>New entry</span>
            </SidebarMenuButton>
          </SidebarMenuItem>
        </SidebarMenu>
      </SidebarHeader>
      <SidebarContent>
        <NavGroup label="Money" items={TAB_ITEMS} />
        <NavGroup label="Tools" items={TOOL_ITEMS} badges={{ "/review": reviewCount }} />
        {isAdminRole(user.role) ? <NavGroup label="Admin" items={ADMIN_ITEMS} /> : null}
      </SidebarContent>
      <SidebarFooter className="p-2">
        <SidebarMenu>
          <SidebarMenuItem>
            <UserMenuTrigger
              side="right"
              align="end"
              trigger={
                <SidebarMenuButton size="lg" className="rounded-lg data-[state=open]:bg-sidebar-accent" tooltip={user.name}>
                  <UserAvatar name={user.name} className="size-8 text-footnote" />
                  <span className="grid min-w-0 flex-1 text-left">
                    <span className="truncate text-subhead">{user.name}</span>
                    <span className="truncate text-caption2 text-ink2">{user.email}</span>
                  </span>
                  <ChevronsUpDown className="ml-auto size-4 text-ink3" />
                </SidebarMenuButton>
              }
            />
          </SidebarMenuItem>
        </SidebarMenu>
      </SidebarFooter>
      <SidebarRail />
    </Sidebar>
  );
}
