import { createFileRoute } from "@tanstack/react-router";
import { PlanPage } from "@/features/plan/components/plan-page";

export const Route = createFileRoute("/_app/plan")({
  head: () => ({ meta: [{ title: "Plan · Trace" }] }),
  // ?setup=1 opens Plan setup (Settings links to it).
  validateSearch: (search: Record<string, unknown>): { setup?: 1 } => (search.setup === 1 || search.setup === "1" ? { setup: 1 } : {}),
  component: PlanRoute,
});

function PlanRoute() {
  const { setup } = Route.useSearch();
  return <PlanPage openSetup={setup === 1} />;
}
