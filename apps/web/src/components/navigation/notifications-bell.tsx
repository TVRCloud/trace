import { Link } from "@tanstack/react-router";
import { Bell } from "lucide-react";
import { useShell } from "@/components/layout/shell-context";
import { cn } from "@/lib/utils";

/**
 * The bell that opens the inbox (/notifications). An ember dot says something is unread (the flag comes through the
 * shell from the `_app` route); the dot is never the only signal, the label changes too. The dot is a plain
 * element, so it costs nothing at first paint.
 */
export function NotificationsBell({ className }: { className?: string }) {
  const { hasUnread } = useShell();
  return (
    <Link
      to="/notifications"
      aria-label={hasUnread ? "Notifications, unread" : "Notifications"}
      className={cn("relative grid shrink-0 place-items-center rounded-full text-ink outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40", className)}
    >
      <Bell className="size-5" strokeWidth={1.9} aria-hidden="true" />
      {hasUnread ? <span data-testid="unread-dot" className="absolute top-[28%] right-[28%] size-2.5 rounded-full bg-hero ring-2 ring-card" aria-hidden="true" /> : null}
    </Link>
  );
}
