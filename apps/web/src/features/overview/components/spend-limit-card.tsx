import { formatMoney } from "@trace/shared/money";
import type { LimitStatus, SpendLimits } from "@trace/shared/overview";
import { TriangleAlert } from "lucide-react";
import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

/**
 * What is left today and this week against the limits from Settings (issue #42). Only the limits that are set are
 * shown. `note` sits under them: with a plan, it says the daily limit is used instead of the plan's per day.
 */
export function SpendLimitCard({ limits, note }: { limits: SpendLimits; note?: ReactNode }) {
  if (!limits.daily && !limits.weekly) return null;
  return (
    <section className="flex flex-col gap-4 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="home-limits">
      <h2 id="home-limits" className="text-headline">
        Spend limit
      </h2>
      {limits.daily ? <LimitRow label="Today" status={limits.daily} /> : null}
      {limits.weekly ? <LimitRow label="This week" status={limits.weekly} /> : null}
      {note}
    </section>
  );
}

function LimitRow({ label, status }: { label: string; status: LimitStatus }) {
  const over = status.left < 0;
  const used = Math.min(100, Math.round((status.spent / status.limit) * 100));
  return (
    <div>
      <div className="flex items-baseline justify-between gap-3">
        <span className="text-body-sm text-ink2">{label}</span>
        <span className={cn("tabular flex items-center gap-1.5 text-subhead", over ? "text-expense" : "text-ink")}>
          {over ? <TriangleAlert className="size-4" aria-hidden="true" /> : null}
          {over ? `${formatMoney(-status.left, { whole: true })} over` : `${formatMoney(status.left, { whole: true })} left`}
        </span>
      </div>
      <div
        role="progressbar"
        aria-label={`${label} limit used`}
        aria-valuemin={0}
        aria-valuemax={100}
        aria-valuenow={used}
        className="mt-2 h-1.5 overflow-hidden rounded-full bg-card2"
      >
        <div className={cn("h-full rounded-full", over ? "bg-expense" : "bg-link")} style={{ width: `${used}%` }} />
      </div>
      <p className="mt-1 text-caption text-ink2">
        {formatMoney(status.spent, { whole: true })} of {formatMoney(status.limit, { whole: true })}
      </p>
    </div>
  );
}
