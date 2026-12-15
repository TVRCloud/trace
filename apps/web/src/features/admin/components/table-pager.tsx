import { ChevronLeft, ChevronRight } from "lucide-react";
import { Button } from "@/components/ui/button";

/** Previous and next under a table, with where you are ("26 to 50 of 213"). The API pages forward by cursor, so there are no page numbers. */
export function TablePager({
  range,
  onPrevious,
  onNext,
  hasPrevious,
  hasNext,
  busy,
}: {
  range: string;
  onPrevious: () => void;
  onNext: () => void;
  hasPrevious: boolean;
  hasNext: boolean;
  busy: boolean;
}) {
  return (
    <nav aria-label="Pages" className="flex flex-wrap items-center justify-between gap-x-3 gap-y-2 border-t border-line2 px-5 py-3">
      <p className="tabular min-w-0 text-footnote text-ink2" aria-live="polite">
        {range}
      </p>
      <div className="flex gap-2">
        <Button variant="secondary" size="sm" onClick={onPrevious} disabled={!hasPrevious || busy}>
          <ChevronLeft aria-hidden="true" /> Previous
        </Button>
        <Button variant="secondary" size="sm" onClick={onNext} disabled={!hasNext || busy}>
          Next <ChevronRight aria-hidden="true" />
        </Button>
      </div>
    </nav>
  );
}
