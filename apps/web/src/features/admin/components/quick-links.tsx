import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { ChevronRight, ShieldCheck } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { adminMeQuery } from "../api/admin-api";
import { visibleAdminLinks } from "../utils/admin-links";
import { AdminCard } from "./admin-card";

const PERMISSION_LABELS: Record<string, string> = {
  "config.read": "See app controls",
  "config.write": "Change app controls",
  "audit.read": "See admin activity",
  "users.read": "See the user list",
  "notifications.send": "Send messages",
};

/** Jump to a page, and what this admin may do (the server checks it again on every call). */
export function QuickLinks() {
  const { data: me } = useQuery(adminMeQuery);
  if (!me) return null;
  return (
    <div className="grid content-start gap-4">
      <AdminCard aria-labelledby="quick-links" className="p-2">
        <h2 id="quick-links" className="px-2 pt-2 pb-1 text-headline">
          Jump to
        </h2>
        <ul>
          {visibleAdminLinks(me.permissions)
            .filter((l) => l.to !== "/admin")
            .map((l) => (
              <li key={l.to}>
                <Link to={l.to} className="flex min-h-12 items-center gap-3 rounded-lg px-2 py-2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
                  <span className="min-w-0 flex-1">
                    <span className="block text-subhead">{l.label}</span>
                    <span className="block truncate text-footnote text-ink2">{l.description}</span>
                  </span>
                  <ChevronRight className="size-4 shrink-0 text-ink3" aria-hidden="true" />
                </Link>
              </li>
            ))}
        </ul>
      </AdminCard>
      <AdminCard aria-labelledby="your-access" className="grid gap-3 p-4">
        <div className="flex items-center gap-2">
          <ShieldCheck className="size-4.5 text-ink2" aria-hidden="true" />
          <h2 id="your-access" className="text-headline">
            Your access
          </h2>
          <Badge variant="neutral" className="ml-auto capitalize">
            {me.role}
          </Badge>
        </div>
        <ul className="flex flex-wrap gap-1.5">
          {me.permissions.map((p) => (
            <li key={p}>
              <Badge variant="outline">{PERMISSION_LABELS[p] ?? p}</Badge>
            </li>
          ))}
        </ul>
      </AdminCard>
    </div>
  );
}
