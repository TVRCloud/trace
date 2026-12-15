import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { CalendarClock } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { QueryState } from "@/components/feedback/query-state";
import { PageHeader } from "@/components/layout/page-header";
import { PeriodStepper } from "@/components/layout/period-stepper";
import { Button } from "@/components/ui/button";
import { useToday } from "@/hooks/use-today";
import { ApiError } from "@/lib/api-error";
import { categoriesQuery } from "@/lib/categories";
import { cn } from "@/lib/utils";
import { weeklyReviewQuery } from "../api/weekly-review-api";
import { shiftWeek, weekRangeText } from "../utils/review-text";
import { WeekSkeleton } from "./week-skeleton";
import { WeeklyReviewBody } from "./weekly-review-body";

/**
 * Weekly recap (issue #42): one week in plain numbers, with arrows to walk
 * back through earlier weeks. The arrows work in every state (loading, failed),
 * and the last week stays on screen, dimmed, while the next one loads.
 */
export function WeeklyReviewPage({ week }: { week?: string }) {
  const navigate = useNavigate();
  const review = useQuery({ ...weeklyReviewQuery(week), placeholderData: keepPreviousData });
  const categories = new Map((useQuery(categoriesQuery).data ?? []).map((c) => [c.id, c]));
  const today = useToday();
  const go = (to?: string) => void navigate({ to: "/weekly-review", search: to ? { week: to } : {} });
  // Shown data matches the asked week only when it isn't the previous week kept on screen.
  const r = review.isPlaceholderData ? undefined : review.data;
  // Without an answer, step from the asked day (or today); a day inside a week is enough for the API.
  const base = r?.from ?? week ?? today;
  const atLatest = r ? r.running : shiftWeek(base, 1) > today;
  const future = review.error instanceof ApiError && review.error.status === 400;

  const label = r ? weekRangeText(r.from, r.to, today || r.to) : atLatest ? "This week" : "Another week";
  // The switcher stays usable in every state; its label is the week on screen.
  const switcher = <PeriodStepper label={label} prevLabel="Week before" nextLabel="Next week" onPrev={() => go(shiftWeek(base, -1))} onNext={() => go(shiftWeek(base, 1))} nextDisabled={atLatest} />;

  return (
    <>
      <PageHeader money title="Weekly recap" back={{ to: "/plan", label: "Back to Plan" }} subtitle="Where the week's money went." actions={switcher} />
      {future ? (
        <EmptyState
          icon={CalendarClock}
          title="That week hasn't happened yet"
          body="A week shows up once it has started."
          action={
            <Button variant="secondary" onClick={() => go()}>
              Go to this week
            </Button>
          }
        />
      ) : (
        <QueryState
          query={review}
          what="load your weekly recap"
          skeleton={
            <WeekSkeleton />
          }
        >
          {(data) => (
            <div aria-busy={review.isPlaceholderData} className={cn("transition-opacity", review.isPlaceholderData && "opacity-60")}>
              <WeeklyReviewBody data={data} categories={categories} today={today} />
            </div>
          )}
        </QueryState>
      )}
    </>
  );
}
