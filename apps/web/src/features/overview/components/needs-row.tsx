import { Link, type LinkProps } from "@tanstack/react-router";
import type { LucideIcon } from "lucide-react";
import { cn } from "@/lib/utils";

const TONES = {
  ember: "bg-hero-home-end text-hero-home-link",
  sea: "bg-hero-plan-end text-hero-plan-link",
  neutral: "bg-card2 text-ink2",
} as const;

/** One row of "Needs you": a toned icon tile, what needs doing, and a line of detail. The whole row is the link. */
export function NeedsRow({ icon: Icon, tone, title, detail, ...link }: { icon: LucideIcon; tone: keyof typeof TONES; title: string; detail: string } & Pick<LinkProps, "to" | "search">) {
  return (
    <Link {...link} className="group flex items-center gap-3 rounded-md bg-card2/70 p-3 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
      <span aria-hidden="true" className={cn("grid size-9 shrink-0 place-items-center rounded-sm", TONES[tone])}>
        <Icon className="size-[1.125rem]" strokeWidth={2} />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-subhead">{title}</span>
        <span className="block truncate text-footnote text-ink2">{detail}</span>
      </span>
    </Link>
  );
}
