import { createFileRoute, redirect } from "@tanstack/react-router";

// An old address kept so bookmarks and links still land (ADR 0036, wave 2.7: one budgets list, on Plan).
export const Route = createFileRoute("/_app/plan_/budgets")({
  beforeLoad: () => {
    throw redirect({ to: "/plan", replace: true });
  },
});
