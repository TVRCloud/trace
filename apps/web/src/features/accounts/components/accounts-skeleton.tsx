import { Card } from "@/components/layout/card";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { AccountsSummarySkeleton } from "./accounts-summary-skeleton";

/** Shaped like the page: the summary tiles, then a panel of account rows (states.md: skeletons, not spinners). */
export function AccountsSkeleton() {
  return (
    <div className="flex flex-col gap-4.5">
      <AccountsSummarySkeleton />
      <Card padding="list">
        <SkeletonRows count={5} label="Loading accounts" />
      </Card>
    </div>
  );
}
