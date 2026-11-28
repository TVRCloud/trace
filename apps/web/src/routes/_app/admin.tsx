import { createFileRoute } from "@tanstack/react-router";
import { AdminLayout } from "@/features/admin/components/admin-layout";

// The admin area (ADR 0021). This route only decides what to show; every
// admin API call is checked on the server (role, permission, origin, password).
export const Route = createFileRoute("/_app/admin")({
  head: () => ({ meta: [{ title: "Admin · Trace" }, { name: "robots", content: "noindex, nofollow" }] }),
  component: AdminLayout,
});
