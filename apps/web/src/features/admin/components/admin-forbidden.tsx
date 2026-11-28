import { Link } from "@tanstack/react-router";
import { ShieldOff } from "lucide-react";
import { buttonVariants } from "@/components/ui/button";

/** What a non-admin sees at /admin: a clear reason and a way back, never a dead end (states.md, Permission denied). */
export function AdminForbidden() {
  return (
    <section role="alert" className="mx-auto flex max-w-[42ch] flex-col items-center gap-3 py-[clamp(3rem,10vh,6rem)] text-center">
      <span className="grid size-14 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
        <ShieldOff className="size-6" />
      </span>
      <h1 className="text-title2">You don't have access to this</h1>
      <p className="text-body-sm text-ink2">The admin area is only for Trace admins. If you think you should have access, ask the owner to grant it.</p>
      <Link to="/overview" className={buttonVariants({ size: "lg" })}>
        Go home
      </Link>
    </section>
  );
}
