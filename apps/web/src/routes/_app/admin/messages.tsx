import { createFileRoute } from "@tanstack/react-router";
import { MessagesPage } from "@/features/admin/components/messages-page";
import { parseMessagesSearch } from "@/features/admin/utils/messages-search";

export const Route = createFileRoute("/_app/admin/messages")({
  head: () => ({ meta: [{ title: "Messages · Admin · Trace" }] }),
  validateSearch: parseMessagesSearch,
  component: Messages,
});

function Messages() {
  const { to, tab, id } = Route.useSearch();
  return <MessagesPage to={to} tab={tab} id={id} />;
}
