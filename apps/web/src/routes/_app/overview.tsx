import { createFileRoute } from "@tanstack/react-router";
import { OverviewPage } from "@/features/overview/components/overview-page";

export const Route = createFileRoute("/_app/overview")({
  head: () => ({ meta: [{ title: "Overview · Trace" }] }),
  component: OverviewPage,
});
