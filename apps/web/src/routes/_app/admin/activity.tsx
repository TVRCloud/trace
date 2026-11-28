import { createFileRoute } from "@tanstack/react-router";
import { ActivityList } from "@/features/admin/components/activity-list";

export const Route = createFileRoute("/_app/admin/activity")({
  head: () => ({ meta: [{ title: "Activity · Admin · Trace" }] }),
  component: ActivityList,
});
