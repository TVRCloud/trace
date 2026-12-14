import type { LucideIcon } from "lucide-react";
import { cn } from "@/lib/utils";

const TONES = {
  ember: "bg-hero-home-end text-hero-home-link",
  sea: "bg-hero-plan-end text-hero-plan-link",
  neutral: "bg-card2 text-ink2",
  ink: "bg-card2 text-ink",
} as const;

/**
 * The tinted icon tile at the start of a row that has no category or account (Needs you, Home bills, notifications):
 * `size-10`, a circle like `CategoryToken` and `AccountIcon`, so every `ListRow` has the same slot. `ink` is for an
 * unread notification.
 */
export function RowIcon({ icon: Icon, tone = "neutral", className }: { icon: LucideIcon; tone?: keyof typeof TONES; className?: string }) {
  return (
    <span aria-hidden="true" className={cn("grid size-10 shrink-0 place-items-center rounded-full", TONES[tone], className)}>
      <Icon className="size-5" strokeWidth={2} />
    </span>
  );
}
