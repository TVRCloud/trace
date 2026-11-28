import { createFileRoute } from "@tanstack/react-router";
import { UsersList } from "@/features/admin/components/users-list";

export const Route = createFileRoute("/_app/admin/users")({
  head: () => ({ meta: [{ title: "Users · Admin · Trace" }] }),
  component: UsersList,
});
