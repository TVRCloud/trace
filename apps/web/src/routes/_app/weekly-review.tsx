import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { WeeklyReviewPage } from "@/features/weekly-review/components/weekly-review-page";

export const Route = createFileRoute("/_app/weekly-review")({
  head: () => ({ meta: [{ title: "Weekly review · Trace" }] }),
  // ?week= is any day of the week to show (YYYY-MM-DD); without it, the running week.
  validateSearch: z.object({ week: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().catch(undefined) }),
  component: WeeklyReviewRoute,
});

function WeeklyReviewRoute() {
  const { week } = Route.useSearch();
  return <WeeklyReviewPage week={week} />;
}
