import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { ShieldCheck } from "lucide-react";
import { adminMeQuery } from "../api/admin-api";
import { ActivityList } from "./activity-list";

const PERMISSION_LABELS: Record<string, string> = {
  "config.read": "See app controls",
  "config.write": "Change app controls",
  "audit.read": "See admin activity",
  "users.read": "See the user list",
};

const time = new Intl.DateTimeFormat("en-IN", { timeStyle: "short" });

/** Admin home: your access, whether changes are confirmed, and the latest activity. */
export function AdminOverview() {
  const { data: me } = useQuery(adminMeQuery);
  if (!me) return null;
  const confirmed = me.stepUpUntil && me.stepUpUntil > Date.now();
  return (
    <div className="grid gap-4">
      <section className="grid gap-3 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="your-access">
        <div className="flex items-center gap-2">
          <ShieldCheck className="size-5 text-link" aria-hidden="true" />
          <h2 id="your-access" className="text-headline">
            Your access
          </h2>
          <span className="ml-auto rounded-full bg-card2 px-2.5 py-0.5 text-caption2 capitalize text-ink2">{me.role}</span>
        </div>
        <ul className="flex flex-wrap gap-2">
          {me.permissions.map((p) => (
            <li key={p} className="rounded-full px-3 py-1 text-footnote text-ink2 ring-1 ring-line2">
              {PERMISSION_LABELS[p] ?? p}
            </li>
          ))}
        </ul>
        <p className="text-footnote text-ink2">
          {confirmed
            ? `Password confirmed until ${time.format(me.stepUpUntil!)}. You can make changes without being asked again.`
            : "You'll be asked for your password before your first change."}
        </p>
      </section>
      <div className="flex items-center justify-between">
        <h2 className="text-headline">Latest activity</h2>
        <Link to="/admin/activity" className="text-footnote font-semibold text-link underline-offset-4 hover:underline">
          See all
        </Link>
      </div>
      <ActivityList limit="preview" />
    </div>
  );
}
