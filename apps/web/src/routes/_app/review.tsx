import { createFileRoute } from "@tanstack/react-router";
import { ReviewPage } from "@/features/review/components/review-page";

export const Route = createFileRoute("/_app/review")({
  head: () => ({ meta: [{ title: "Review · Trace" }] }),
  component: ReviewPage,
});
