import type { LucideIcon } from "lucide-react";
import { cn } from "@/lib/utils";

/** The icon in a round tile that heads every empty, not-found and error state: one colour (`link`), so they read as one family. `inline` is the small tile for a row inside a panel. */
export function IconTile({ icon: Icon, size = "lg", className }: { icon: LucideIcon; size?: "lg" | "inline"; className?: string }) {
  return (
    <span className={cn("grid shrink-0 place-items-center rounded-full text-link", size === "lg" ? "mb-1 size-14 bg-card2" : "size-11 bg-card", className)} aria-hidden="true">
      <Icon className={size === "lg" ? "size-6" : "size-5"} />
    </span>
  );
}
