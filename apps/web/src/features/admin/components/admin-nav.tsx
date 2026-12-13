import { Link } from "@tanstack/react-router";
import { Activity, LayoutDashboard, type LucideIcon, Megaphone, MessageSquareOff, SlidersHorizontal, Users } from "lucide-react";
import { type AdminLink, visibleAdminLinks } from "../utils/admin-links";

const ICONS: Record<AdminLink["to"], LucideIcon> = {
  "/admin": LayoutDashboard,
  "/admin/users": Users,
  "/admin/messages": Megaphone,
  "/admin/activity": Activity,
  "/admin/controls": SlidersHorizontal,
  "/admin/unmatched": MessageSquareOff,
};

/**
 * The console's side menu. From 1024 px it is a column that stays in view while the page scrolls; below, a row that
 * scrolls sideways. The current page has a raised fill, bolder text and an ember bar (the one use of the accent here).
 */
export function AdminNav({ permissions }: { permissions: readonly string[] }) {
  return (
    <nav aria-label="Admin" className="-mx-1 min-w-0 lg:sticky lg:top-6 lg:mx-0">
      <ul className="flex gap-1 overflow-x-auto px-1 pb-2 lg:flex-col lg:overflow-visible lg:px-0 lg:pb-0">
        {visibleAdminLinks(permissions).map(({ to, label, exact }) => {
          const Icon = ICONS[to];
          return (
            <li key={to} className="shrink-0">
              <Link
                to={to}
                activeOptions={{ exact }}
                className="relative flex min-h-11 items-center gap-2.5 rounded-lg px-3 text-subhead text-ink2 outline-none transition-colors hover:bg-card2 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 data-[status=active]:bg-card data-[status=active]:font-semibold data-[status=active]:text-ink data-[status=active]:ring-1 data-[status=active]:ring-line2 data-[status=active]:before:absolute data-[status=active]:before:inset-x-3 data-[status=active]:before:bottom-0 data-[status=active]:before:h-0.5 data-[status=active]:before:rounded-full data-[status=active]:before:bg-hero lg:data-[status=active]:before:inset-x-auto lg:data-[status=active]:before:inset-y-2.5 lg:data-[status=active]:before:left-0 lg:data-[status=active]:before:h-auto lg:data-[status=active]:before:w-0.5"
              >
                <Icon className="size-4.5" aria-hidden="true" />
                {label}
              </Link>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}
