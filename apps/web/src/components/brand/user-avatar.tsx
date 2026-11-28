import { avatarGradientFor } from "@trace/ui-tokens";
import { User } from "lucide-react";
import { cn } from "@/lib/utils";

/** The person's initial on a round gradient picked from their name (same as the mobile app). */
export function UserAvatar({ name, className }: { name: string; className?: string }) {
  const [from, to] = avatarGradientFor(name);
  const initial = name.trim().charAt(0).toUpperCase();
  return (
    <span
      aria-hidden="true"
      className={cn("grid size-9 shrink-0 place-items-center rounded-full text-subhead text-white ring-1 ring-white/30", className)}
      style={{ background: `linear-gradient(135deg, ${from}, ${to})` }}
    >
      {initial || <User className="size-1/2" />}
    </span>
  );
}
