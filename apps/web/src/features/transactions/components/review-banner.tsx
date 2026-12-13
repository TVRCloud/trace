import { Link } from "@tanstack/react-router";
import { ChevronRight, ListChecks } from "lucide-react";
import { useShell } from "@/components/layout/shell-context";

/** "3 payments to review": a quiet card above the list that opens Review. Hidden when nothing waits. The count is the shell's, so it costs no request. */
export function ReviewBanner() {
  const { reviewCount } = useShell();
  if (reviewCount <= 0) return null;
  return (
    <Link to="/review" className="group flex items-center gap-3 rounded-xl bg-card p-4 ring-1 ring-line2 outline-none transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40">
      <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-link group-hover:bg-card" aria-hidden="true">
        <ListChecks className="size-5" />
      </span>
      <span className="min-w-0 flex-1 truncate text-headline">{reviewCount === 1 ? "1 payment to review" : `${reviewCount} payments to review`}</span>
      <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
    </Link>
  );
}
