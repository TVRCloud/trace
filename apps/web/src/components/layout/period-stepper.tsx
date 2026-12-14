import { ChevronLeft, ChevronRight } from "lucide-react";
import { Button } from "@/components/ui/button";

/** Previous / label / next in one pill track: the month on Plan, the week on Weekly recap. */
export function PeriodStepper({
  label,
  prevLabel,
  nextLabel,
  onPrev,
  onNext,
  prevDisabled,
  nextDisabled,
}: {
  label: string;
  prevLabel: string;
  nextLabel: string;
  onPrev: () => void;
  onNext: () => void;
  prevDisabled?: boolean;
  nextDisabled?: boolean;
}) {
  return (
    <div className="flex items-center rounded-full bg-card2 p-1">
      <Button type="button" variant="ghost" size="icon" aria-label={prevLabel} disabled={prevDisabled} onClick={onPrev}>
        <ChevronLeft aria-hidden="true" />
      </Button>
      <span aria-live="polite" className="min-w-[8.5rem] text-center text-subhead font-medium">
        {label}
      </span>
      <Button type="button" variant="ghost" size="icon" aria-label={nextLabel} disabled={nextDisabled} onClick={onNext}>
        <ChevronRight aria-hidden="true" />
      </Button>
    </div>
  );
}
