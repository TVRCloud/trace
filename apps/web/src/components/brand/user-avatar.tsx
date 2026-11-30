import { User } from "lucide-react";
import { cn } from "@/lib/utils";

/** The person's initial on a flat disc: a raised surface with a hairline, the initial in secondary ink. */
export function UserAvatar({ name, className }: { name: string; className?: string }) {
  const initial = name.trim().charAt(0).toUpperCase();
  return (
    <span aria-hidden="true" className={cn("grid size-9 shrink-0 place-items-center rounded-full bg-card2 text-subhead text-ink2 ring-1 ring-line2", className)}>
      {initial || <User className="size-1/2" />}
    </span>
  );
}
