import { createFileRoute } from "@tanstack/react-router";
import { PlanPage } from "@/features/plan/components/plan-page";

/** `setup` opens "Plan your month" (`weekly` with the weekly amount focused); `add=budget` opens the new-budget form. Anything else is ignored. */
type PlanSearch = { setup?: 1 | "weekly"; add?: "budget" };

export const Route = createFileRoute("/_app/plan")({
  head: () => ({ meta: [{ title: "Plan · Trace" }] }),
  validateSearch: (search: Record<string, unknown>): PlanSearch => {
    if (search.setup === 1 || search.setup === "1") return { setup: 1 };
    if (search.setup === "weekly") return { setup: "weekly" };
    if (search.add === "budget") return { add: "budget" };
    return {};
  },
  component: PlanRoute,
});

function PlanRoute() {
  const { setup, add } = Route.useSearch();
  return <PlanPage openSetup={setup} openAdd={add === "budget"} />;
}
