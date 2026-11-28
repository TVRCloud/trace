import { createFileRoute, redirect } from "@tanstack/react-router";

// Old address for the signed-in home; kept so bookmarks still work.
export const Route = createFileRoute("/app/")({
  beforeLoad: () => {
    throw redirect({ to: "/overview", replace: true });
  },
});
