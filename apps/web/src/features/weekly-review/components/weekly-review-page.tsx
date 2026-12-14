import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { CalendarClock, ChevronLeft, ChevronRight } from "lucide-react";
import { QueryState } from "@/components/feedback/query-state";
import { PageHeader } from "@/components/layout/page-header";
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
  const switcher = (
    <div className="flex items-center rounded-full bg-card p-1 ring-1 ring-line2">
      <Button variant="ghost" size="icon-sm" aria-label="Week before" onClick={() => go(shiftWeek(base, -1))}>
        <ChevronLeft />
      </Button>
      <span className="min-w-[8.5rem] text-center text-subhead" aria-live="polite">
        {label}
      </span>
      <Button variant="ghost" size="icon-sm" aria-label="Next week" disabled={atLatest} onClick={() => go(shiftWeek(base, 1))}>
        <ChevronRight />
      </Button>
    </div>
  );

  return (
    <>
      <PageHeader title="Weekly recap" back={{ to: "/plan", label: "Back to Plan" }} subtitle="Where the week's money went." actions={switcher} />
      {future ? (
        <section role="alert" className="flex flex-col items-center gap-2 rounded-lg bg-card px-6 py-[clamp(2rem,6vw,3.5rem)] text-center ring-1 ring-line2">
          <span className="mb-1 grid size-14 place-items-center rounded-full bg-card2 text-ink2" aria-hidden="true">
            <CalendarClock className="size-6" />
          </span>
          <p className="text-body text-ink">That week hasn't happened yet.</p>
          <Button className="mt-2" variant="secondary" onClick={() => go()}>
            Go to this week
          </Button>
        </section>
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
