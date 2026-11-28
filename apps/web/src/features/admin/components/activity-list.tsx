import { useQuery } from "@tanstack/react-query";
import { CircleAlert, ShieldCheck, SlidersHorizontal, Users } from "lucide-react";
import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { type AuditEntry, adminAuditQuery } from "../api/admin-api";
import { describeAudit } from "../utils/describe-audit";

const dateTime = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

const ICONS: Record<string, typeof SlidersHorizontal> = {
  "config.change": SlidersHorizontal,
  "step_up.success": ShieldCheck,
  "step_up.failure": CircleAlert,
  "users.view": Users,
};

function Entry({ entry }: { entry: AuditEntry }) {
  const Icon = ICONS[entry.action] ?? SlidersHorizontal;
  return (
    <li className="flex gap-3 py-3">
      <span className="mt-0.5 grid size-8 shrink-0 place-items-center rounded-full bg-card2 text-ink2" aria-hidden="true">
        <Icon className="size-4" />
      </span>
      <div className="min-w-0">
        <p className="text-body-sm">{describeAudit(entry)}</p>
        <p className="text-caption2 text-ink3">
          {entry.actor?.name ?? "Unknown"} · {dateTime.format(entry.createdAt)}
          {entry.requestId ? <> · ref <span className="font-mono">{entry.requestId.slice(0, 12)}</span></> : null}
        </p>
      </div>
    </li>
  );
}

function Page({ before, onMore }: { before?: number; onMore: (next: number) => void }) {
  const { data, isPending, isError, refetch } = useQuery(adminAuditQuery(before));
  if (isPending) return <Skeleton className="h-40 rounded-xl" aria-label="Loading activity" />;
  if (isError || !data) {
    return (
      <p role="alert" className="py-4 text-body-sm text-ink2">
        Couldn't load activity.{" "}
        <button type="button" className="font-semibold text-link underline-offset-4 hover:underline" onClick={() => void refetch()}>
          Try again
        </button>
      </p>
    );
  }
  if (!before && data.entries.length === 0) {
    return <p className="py-6 text-center text-body-sm text-ink2">No admin activity yet. Changes and user-list views appear here.</p>;
  }
  return (
    <>
      <ul className="divide-y divide-line2">
        {data.entries.map((entry) => (
          <Entry key={entry.id} entry={entry} />
        ))}
      </ul>
      {data.nextBefore ? (
        <div className="pt-3">
          <Button variant="secondary" onClick={() => onMore(data.nextBefore!)}>
            Show older
          </Button>
        </div>
      ) : null}
    </>
  );
}

/** The permanent admin activity log, newest first, 50 at a time (ADR 0021). */
export function ActivityList({ limit }: { limit?: "preview" }) {
  const [pages, setPages] = useState<(number | undefined)[]>([undefined]);
  const shown = limit === "preview" ? pages.slice(0, 1) : pages;
  return (
    <section className="rounded-xl bg-card px-5 py-2 ring-1 ring-line2" aria-label="Admin activity">
      {shown.map((before, i) => (
        <Page key={before ?? "latest"} before={before} onMore={(next) => i === pages.length - 1 && limit !== "preview" && setPages([...pages, next])} />
      ))}
    </section>
  );
}
