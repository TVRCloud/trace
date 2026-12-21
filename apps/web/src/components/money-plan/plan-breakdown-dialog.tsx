import { useQuery } from "@tanstack/react-query";
import { CardError } from "@/components/feedback/card-error";
import { Reserved } from "@/components/feedback/reserved";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { categoriesQuery } from "@/lib/categories";
import { planQuery } from "@/lib/money-plan";
import { PlanBreakdown } from "./plan-breakdown";

/**
 * The breakdown in a dialog (a bottom sheet on a phone). It reads the month's plan (cached when opened from Plan,
 * one request from Overview). `onEdit` offers "Change take-home pay or split", which opens the setup.
 */
export function PlanBreakdownDialog({ open, month, onClose, onEdit }: { open: boolean; month: string; onClose: () => void; onEdit?: () => void }) {
  return (
    <Dialog open={open} onOpenChange={(next) => (next ? null : onClose())}>
      {open ? (
        <DialogContent className="max-h-[92dvh] w-[min(100%-2rem,34rem)] overflow-y-auto overscroll-contain sm:max-w-[34rem] max-sm:top-auto max-sm:bottom-0 max-sm:w-full max-sm:max-w-full max-sm:translate-y-0 max-sm:rounded-b-none max-sm:pb-[max(1rem,env(safe-area-inset-bottom))]">
          <DialogHeader>
            <DialogTitle className="text-title2">How this is worked out</DialogTitle>
            <DialogDescription className="text-body-sm text-ink2">What was received, less what's set aside, spent and still due.</DialogDescription>
          </DialogHeader>
          <Body month={month} />
          {onEdit ? (
            <Button variant="secondary" onClick={onEdit}>
              Change take-home pay or split
            </Button>
          ) : null}
        </DialogContent>
      ) : null}
    </Dialog>
  );
}

function Body({ month }: { month: string }) {
  const plan = useQuery(planQuery(month));
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const loading = useDelayedLoading(plan.isPending);
  if (plan.data) return <PlanBreakdown plan={plan.data} categories={categories} />;
  if (plan.isError) return <CardError error={plan.error} what="load how this is worked out" onRetry={() => void plan.refetch()} retrying={plan.isFetching} />;
  return (
    <Reserved visible={loading}>
      <SkeletonRows count={5} label="Loading the breakdown" />
    </Reserved>
  );
}
