import { Link, useRouterState } from "@tanstack/react-router";
import { ChevronsUpDown, Plus } from "lucide-react";
import { BrandLockup, BrandMark } from "@/components/brand/brand-mark";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarHeader,
  SidebarMenu,
  SidebarMenuBadge,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarRail,
} from "@/components/ui/sidebar";
import { NotificationsBell } from "./notifications-bell";
import { NAV_ITEMS } from "./nav-items";
import { UserMenuTrigger } from "./user-menu-trigger";

function NavList({ badges }: { badges?: Partial<Record<string, number>> }) {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  return (
    <SidebarMenu>
      {NAV_ITEMS.map((item) => {
        const active = pathname === item.to || pathname.startsWith(`${item.to}/`) || (item.to === "/transactions" && pathname === "/review");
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
  );
}

/**
 * Desktop navigation (1024 px and up): a floating sidebar in the Graphite
 * look that collapses to icons (⌘B). A flat list of the four destinations that also
 * drive the phone tab bar; New entry at the top, the user menu (Settings, Admin) at the foot.
 */
export function AppSidebar() {
  const { user, openNewEntry, reviewCount } = useShell();
  return (
    <Sidebar variant="floating" collapsible="icon">
      <SidebarHeader className="gap-3 p-3">
        <div className="flex items-center gap-1 group-data-[collapsible=icon]:flex-col">
          <Link to="/overview" aria-label="Trace home" className="flex h-10 min-w-0 flex-1 items-center rounded-md px-1 outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
            <BrandLockup className="group-data-[collapsible=icon]:hidden" />
            <BrandMark className="hidden size-8 group-data-[collapsible=icon]:block" />
          </Link>
          <NotificationsBell className="size-10 group-data-[collapsible=icon]:size-8" />
        </div>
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
        <div className="px-2">
          <NavList badges={{ "/transactions": reviewCount }} />
        </div>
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
