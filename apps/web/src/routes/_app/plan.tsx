import { createFileRoute } from "@tanstack/react-router";
import { PlanPage } from "@/features/plan/components/plan-page";

export const Route = createFileRoute("/_app/plan")({
  head: () => ({ meta: [{ title: "Plan · Trace" }] }),
  component: PlanPage,
});
