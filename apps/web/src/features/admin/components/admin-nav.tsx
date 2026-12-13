import { Link } from "@tanstack/react-router";
import { Activity, LayoutDashboard, type LucideIcon, Megaphone, MessageSquareOff, SlidersHorizontal, Users } from "lucide-react";
import { type AdminLink, visibleAdminLinks } from "../utils/admin-links";

const ICONS: Record<AdminLink["to"], LucideIcon> = {
  "/admin": LayoutDashboard,
  "/admin/controls": SlidersHorizontal,
  "/admin/users": Users,
  "/admin/activity": Activity,
  "/admin/unmatched": MessageSquareOff,
  "/admin/messages": Megaphone,
};

/** The admin area's own tabs; "Messages" only for someone who may send them. */
export function AdminNav({ permissions }: { permissions: readonly string[] }) {
  return (
    <nav aria-label="Admin" className="-mx-1 flex gap-1 overflow-x-auto pb-1">
      {visibleAdminLinks(permissions).map(({ to, label, exact }) => {
        const Icon = ICONS[to];
        return (
          <Link
            key={to}
            to={to}
            activeOptions={{ exact }}
            className="flex shrink-0 items-center gap-2 rounded-full px-3.5 py-2 text-footnote text-ink2 outline-none ring-1 ring-transparent transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40 data-[status=active]:bg-card2 data-[status=active]:font-semibold data-[status=active]:text-ink"
          >
            <Icon className="size-4" aria-hidden="true" />
            {label}
          </Link>
        );
      })}
    </nav>
  );
}
