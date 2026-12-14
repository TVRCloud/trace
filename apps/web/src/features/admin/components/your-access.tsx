import { ShieldCheck } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import type { AdminMe } from "../api/admin-api";
import { AdminCard } from "./admin-card";

const PERMISSION_LABELS: Record<string, string> = {
  "config.read": "See app controls",
  "config.write": "Change app controls",
  "audit.read": "See admin activity",
  "users.read": "See the user list",
  "notifications.send": "Send messages",
};

/** What this admin may do, in one slim band (the server checks it again on every call). */
export function YourAccess({ me }: { me: AdminMe }) {
  return (
    <AdminCard aria-labelledby="your-access" className="flex flex-wrap items-center gap-x-4 gap-y-2 px-5 py-4">
      <div className="flex items-center gap-2">
        <ShieldCheck className="size-4.5 text-ink2" aria-hidden="true" />
        <h2 id="your-access" className="text-headline">
          Your access
        </h2>
        <Badge variant="neutral" className="capitalize">
          {me.role}
        </Badge>
      </div>
      <ul className="flex min-w-0 flex-wrap gap-1.5">
        {me.permissions.map((p) => (
          <li key={p}>
            <Badge variant="outline">{PERMISSION_LABELS[p] ?? p}</Badge>
          </li>
        ))}
      </ul>
    </AdminCard>
  );
}
