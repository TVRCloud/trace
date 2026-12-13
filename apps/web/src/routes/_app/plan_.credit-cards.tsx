import { createFileRoute, redirect } from "@tanstack/react-router";

// An old address kept so bookmarks and links still land (ADR 0036, wave 2.7: cards live inside Accounts).
export const Route = createFileRoute("/_app/plan_/credit-cards")({
  beforeLoad: () => {
    throw redirect({ to: "/accounts/cards", replace: true });
  },
});
