import { createFileRoute } from "@tanstack/react-router";
import { GetAppPage } from "@/features/get-app/components/get-app-page";

export const Route = createFileRoute("/get-app")({
  head: () => ({ meta: [{ title: "Get the Android app · Trace" }] }),
  component: GetAppPage,
});
