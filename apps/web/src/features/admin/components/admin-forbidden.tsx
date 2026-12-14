import { Link } from "@tanstack/react-router";
import { ShieldOff } from "lucide-react";
import { EmptyState } from "@/components/feedback/empty-state";
import { buttonVariants } from "@/components/ui/button";

/** What a non-admin sees at /admin: a clear reason and a way back, never a dead end (states.md, Permission denied). */
export function AdminForbidden() {
  return (
    <EmptyState
      role="alert"
      headingLevel={1}
      icon={ShieldOff}
      title="You don't have access to this"
      body="The admin area is only for Trace admins. If you think you should have access, ask the owner to grant it."
      action={
        <Link to="/overview" className={buttonVariants({ size: "lg" })}>
          Go home
        </Link>
      }
    />
  );
}
