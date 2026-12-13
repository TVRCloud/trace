import { Link } from "@tanstack/react-router";
import { Activity, LayoutDashboard, MessageSquareOff, SlidersHorizontal, Users } from "lucide-react";

const LINKS = [
  { to: "/admin", label: "Overview", icon: LayoutDashboard, exact: true },
  { to: "/admin/controls", label: "App controls", icon: SlidersHorizontal, exact: false },
  { to: "/admin/users", label: "Users", icon: Users, exact: false },
  { to: "/admin/activity", label: "Activity", icon: Activity, exact: false },
  { to: "/admin/unmatched", label: "Unmatched messages", icon: MessageSquareOff, exact: false },
] as const;

/** The admin area's own tabs. */
export function AdminNav() {
  return (
    <nav aria-label="Admin" className="-mx-1 flex gap-1 overflow-x-auto pb-1">
      {LINKS.map(({ to, label, icon: Icon, exact }) => (
        <Link
          key={to}
          to={to}
          activeOptions={{ exact }}
          className="flex shrink-0 items-center gap-2 rounded-full px-3.5 py-2 text-footnote text-ink2 outline-none ring-1 ring-transparent transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40 data-[status=active]:bg-card2 data-[status=active]:font-semibold data-[status=active]:text-ink"
        >
          <Icon className="size-4" aria-hidden="true" />
          {label}
        </Link>
      ))}
    </nav>
  );
}
