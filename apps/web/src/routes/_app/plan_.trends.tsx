import { createFileRoute } from "@tanstack/react-router";
import { TrendsPage } from "@/features/trends/components/trends-page";

export const Route = createFileRoute("/_app/plan_/trends")({
  head: () => ({ meta: [{ title: "Trends · Trace" }] }),
  component: TrendsPage,
});
