import {
  Activity,
  Bell,
  ArrowDownUp,
  CalendarDays,
  CalendarSync,
  ChartLine,
  ChartPie,
  CreditCard,
  House,
  LayoutDashboard,
  type LucideIcon,
  Megaphone,
  MessageSquareOff,
  MessageSquareText,
  PiggyBank,
  Settings,
  SlidersHorizontal,
  Users,
  Wallet,
} from "lucide-react";

// Every navigation destination, defined once: the sidebar (desktop and tablet, a sheet on phones), the command
// palette, the bottom tab bar (phones) and page titles all read from here. ADR 0037 and its amendments: the sidebar
// has two groups (Menu, Account); Review, Weekly recap, Notifications and Budgets (group "more") and the admin pages
// are reached from the palette and their own doors, not the sidebar; the bottom bar keeps the four tabs.

export type NavPath =
  | "/overview"
  | "/transactions"
  | "/review"
  | "/recurring"
  | "/plan"
  | "/plan/trends"
  | "/weekly-review"
  | "/notifications"
  | "/settings"
  | "/accounts"
  | "/accounts/cards"
  | "/admin"
  | "/admin/users"
  | "/admin/messages"
  | "/admin/activity"
  | "/admin/controls"
  | "/admin/unmatched";

export type NavItem = {
  to: NavPath;
  /** A section of the page (Budgets is the budgets list on Plan). Such an item is never marked current: its page's own item is. */
  hash?: string;
  label: string;
  icon: LucideIcon;
  description: string;
  /** The count shown as a badge: payments waiting in Review. */
  badge?: "review";
  /** An admin permission the page needs; the sidebar hides it without it (the API checks again). */
  permission?: string;
};

export type NavGroup = {
  id: "menu" | "more" | "account" | "admin";
  label: string;
  items: readonly NavItem[];
};

export const NAV_GROUPS: readonly NavGroup[] = [
  {
    id: "menu",
    label: "Menu",
    items: [
      { to: "/overview", label: "Home", icon: House, description: "Today at a glance" },
      { to: "/transactions", label: "Transactions", icon: ArrowDownUp, description: "Every payment, by day", badge: "review" },
      { to: "/plan", label: "Plan", icon: ChartPie, description: "What's left to spend, and your budgets" },
      { to: "/recurring", label: "Bills", icon: CalendarSync, description: "Payments that repeat, and when they're due" },
      { to: "/accounts", label: "Accounts", icon: Wallet, description: "Banks, cash and wallets" },
      { to: "/accounts/cards", label: "Cards", icon: CreditCard, description: "What you owe and your limits" },
      { to: "/plan/trends", label: "Trends", icon: ChartLine, description: "How your months compare" },
    ],
  },
  {
    id: "account",
    label: "Account",
    items: [{ to: "/settings", label: "Settings", icon: Settings, description: "Currency, week, plan and your account" }],
  },
];

/** Pages the sidebar does not list (palette and page titles still do): Review, Weekly recap, Notifications (the header bell is its door) and Budgets. */
export const MORE_GROUP: NavGroup = {
  id: "more",
  label: "More",
  items: [
    { to: "/review", label: "Review", icon: MessageSquareText, description: "Payments waiting for a look" },
    { to: "/weekly-review", label: "Weekly recap", icon: CalendarDays, description: "How last week went" },
    { to: "/notifications", label: "Notifications", icon: Bell, description: "What Trace told you" },
    { to: "/plan", hash: "plan-budgets", label: "Budgets", icon: PiggyBank, description: "A limit for each category" },
  ],
};

export const ADMIN_GROUP: NavGroup = {
  id: "admin",
  label: "Admin",
  items: [
    { to: "/admin", label: "Dashboard", icon: LayoutDashboard, description: "How the app is doing" },
    { to: "/admin/users", label: "Users", icon: Users, description: "Everyone with an account" },
    { to: "/admin/messages", label: "Messages", icon: Megaphone, description: "Write to users", permission: "notifications.send" },
    { to: "/admin/activity", label: "Activity", icon: Activity, description: "What admins changed" },
    { to: "/admin/controls", label: "App controls", icon: SlidersHorizontal, description: "Settings every app picks up" },
    { to: "/admin/unmatched", label: "Unmatched", icon: MessageSquareOff, description: "Bank messages nothing could read" },
  ],
};

/** The four phone tabs (ADR 0037): the sidebar's own items, in the bottom bar's order. */
export const TAB_PATHS = ["/overview", "/transactions", "/plan", "/accounts"] as const satisfies readonly NavPath[];
export const TAB_ITEMS: readonly NavItem[] = TAB_PATHS.map((to) => NAV_GROUPS.flatMap((g) => g.items).find((i) => i.to === to)!);

/**
 * Whether the Admin group shows: the session's role is an admin role, or `/api/admin/me` answered (`me` not null).
 * The session's role can lag a role change (cookie cache), so either one is enough; a 403 there is `null`.
 */
export function showAdmin(sessionIsAdmin: boolean, me: { permissions: readonly string[] } | null | undefined): boolean {
  return sessionIsAdmin || Boolean(me);
}

/** The sidebar's groups: Menu and Account, for everyone. Admin pages open from the account menu. */
export function sidebarGroups(): readonly NavGroup[] {
  return NAV_GROUPS;
}

/**
 * Every page the palette lists: the sidebar's groups, then More, then (admins only, once their permissions are known
 * (`permissions`) only the pages they may open; while loading every admin page shows, the API refuses what isn't allowed) Admin.
 */
export function navGroups(isAdmin: boolean, permissions?: readonly string[]): readonly NavGroup[] {
  const base = [...NAV_GROUPS, MORE_GROUP];
  if (!isAdmin) return base;
  const items = ADMIN_GROUP.items.filter((i) => !i.permission || !permissions || permissions.includes(i.permission));
  return [...base, { ...ADMIN_GROUP, items }];
}

/** Whether `pathname` belongs to the item. A path claims its children, unless a longer item claims them first. */
export function isNavActive(pathname: string, item: NavItem, items: readonly NavItem[]): boolean {
  const path = pathname.replace(/\/+$/, "") || "/";
  const under = (to: string) => path === to || path.startsWith(`${to}/`);
  if (item.hash || !under(item.to)) return false;
  return !items.some((other) => other !== item && !other.hash && other.to.length > item.to.length && under(other.to));
}

/** The phone tab a path belongs to, or -1: a tab claims its pages (Review sits under Transactions; Trends, Bills and the Weekly recap under Plan; Credit cards under Accounts). */
export function tabIndexFor(pathname: string): number {
  const path = pathname.replace(/\/+$/, "") || "/";
  const under = (to: string) => path === to || path.startsWith(`${to}/`);
  if (under("/review")) return TAB_PATHS.indexOf("/transactions");
  if (under("/recurring") || under("/weekly-review")) return TAB_PATHS.indexOf("/plan");
  return TAB_PATHS.findIndex(under);
}
