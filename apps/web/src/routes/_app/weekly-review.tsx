import { createFileRoute } from "@tanstack/react-router";
import { WeeklyReviewPage } from "@/features/weekly-review/components/weekly-review-page";
import { optionalDate } from "@/utils/search-params";

export const Route = createFileRoute("/_app/weekly-review")({
  head: () => ({ meta: [{ title: "Weekly review · Trace" }] }),
  // ?week= is any day of the week to show (YYYY-MM-DD); without it, the running week.
  validateSearch: (search: Record<string, unknown>): { week?: string } => ({ week: optionalDate(search.week) }),
  component: WeeklyReviewRoute,
});

function WeeklyReviewRoute() {
  const { week } = Route.useSearch();
  return <WeeklyReviewPage week={week} />;
}
