import { createFileRoute } from "@tanstack/react-router";
import { OverviewPlaceholder } from "@/features/overview/components/overview-placeholder";

export const Route = createFileRoute("/_app/app")({
  head: () => ({ meta: [{ title: "Overview · Trace" }] }),
  component: function Overview() {
    const { session } = Route.useRouteContext();
    return <OverviewPlaceholder name={session.user.name} email={session.user.email} />;
  },
});
