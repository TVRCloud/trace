import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { StatStrip } from "@/components/layout/stat-strip";
import { StatTile } from "@/components/layout/stat-tile";
import { BILLS_END_GUTTER } from "../utils/bills-gutter";

/** The Bills list while it loads, in its shape: the tiles, then a panel of rows. */
export function BillsSkeleton() {
  return (
    <div aria-busy="true" className="flex flex-col gap-4.5">
      <StatStrip phoneCols={2} aria-hidden="true">
        {["Next 7 days", "Rest of this month", "Repeating spends a month"].map((label) => (
          <StatTile key={label} label={label} value="" state="loading" density="compact" />
        ))}
      </StatStrip>
      <Card as="div" padding="list">
        <SkeletonRows count={5} cells={3} endGutter={BILLS_END_GUTTER} label="Loading your bills" />
      </Card>
    </div>
  );
}
