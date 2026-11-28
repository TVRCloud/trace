import { createFileRoute } from "@tanstack/react-router";
import { AppControlsPanel } from "@/features/admin/components/app-controls-panel";

export const Route = createFileRoute("/_app/admin/controls")({
  head: () => ({ meta: [{ title: "App controls · Admin · Trace" }] }),
  component: AppControlsPanel,
});
