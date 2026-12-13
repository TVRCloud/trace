import { createFileRoute } from "@tanstack/react-router";
import { UnmatchedMessages } from "@/features/admin/components/unmatched-messages";

export const Route = createFileRoute("/_app/admin/unmatched")({
  head: () => ({ meta: [{ title: "Unmatched messages · Admin · Trace" }] }),
  component: UnmatchedMessages,
});
