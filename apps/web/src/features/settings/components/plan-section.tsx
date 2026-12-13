import { useQuery } from "@tanstack/react-query";
import { formatMoney } from "@trace/shared/money";
import { Suspense, lazy, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { Button } from "@/components/ui/button";
import { settingsQuery } from "@/lib/settings";
import { splitLabel } from "@trace/shared/plan-split";

// Not visible at first paint: load on first use (design.md 7).
const PlanSetupDialog = lazy(() => import("@/components/money-plan/plan-setup-dialog").then((m) => ({ default: m.PlanSetupDialog })));

/** Settings → Plan (ADR 0036): take-home pay and the split as they are, and the setup sheet to change them, categories' buckets and savings accounts. */
export function PlanSection() {
  const query = useQuery(settingsQuery);
  const [open, setOpen] = useState(false);
  if (query.isPending) return <SkeletonCard label="Loading your plan" lines={2} />;
  const s = query.data;
  return (
    <section className="flex flex-col gap-4 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="settings-plan">
      <div>
        <h2 id="settings-plan" className="text-headline">
          Plan
        </h2>
        <p className="text-footnote text-ink2">What you take home and how it's split. Left to spend on Overview and Plan works from these.</p>
      </div>
      {s ? (
        <dl className="grid grid-cols-1 gap-3 sm:grid-cols-2">
          <div>
            <dt className="text-footnote text-ink2">Take-home pay a month</dt>
            <dd className="tabular text-body">{s.monthlyIncome === null ? "Not set (your 3-month average is used)" : formatMoney(s.monthlyIncome, { whole: true })}</dd>
          </div>
          <div>
            <dt className="text-footnote text-ink2">Needs, wants, savings</dt>
            <dd className="tabular text-body">{s.split ? splitLabel(s.split) : "Not split"}</dd>
          </div>
        </dl>
      ) : (
        <CardError error={query.error} what="load your plan" onRetry={() => void query.refetch()} retrying={query.isRefetching} />
      )}
      <div>
        <Button variant="secondary" onClick={() => setOpen(true)} disabled={!s}>
          {s && (s.monthlyIncome !== null || s.split) ? "Edit plan" : "Plan your month"}
        </Button>
      </div>
      {open ? (
        <Suspense fallback={null}>
          <PlanSetupDialog open={open} onClose={() => setOpen(false)} />
        </Suspense>
      ) : null}
    </section>
  );
}
