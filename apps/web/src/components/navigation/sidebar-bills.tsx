import { useQuery } from "@tanstack/react-query";
import { formatWhole } from "@trace/shared/money";
import { Receipt } from "lucide-react";
import { Link } from "@tanstack/react-router";
import { useSidebar } from "@/components/ui/sidebar";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useToday } from "@/hooks/use-today";
import { recurringQuery } from "@/lib/recurring";
import { dueDayText, dueThisWeek } from "@/lib/recurring-view";
import { shortDay } from "@trace/shared/dates";
import { cn } from "@/lib/utils";

/** Bills shown in the sidebar, soonest first. */
const SHOWN = 3;
/** How far ahead a bill counts as upcoming here. */
const DAYS_AHEAD = 31;

/**
 * "Upcoming bills" in the sidebar (Home redesign): the next three bills with their day and amount, the first one
 * tinted with the ember. Shares the Bills page's cached request, asked for only while the panel is open. Hidden on the rail, with nothing due, and while the
 * answer is missing (a quiet block is better than an error in the menu).
 */
export function SidebarBills() {
  const today = useToday();
  const { mask } = useHideBalance();
  const { state, isMobile, openMobile } = useSidebar();
  // Only asked for while someone can see it (the open panel, or the open phone sheet), and not again on every window focus.
  const query = useQuery({ ...recurringQuery, enabled: isMobile ? openMobile : state === "expanded", refetchOnWindowFocus: false });
  const due = dueThisWeek(query.data ?? [], today, DAYS_AHEAD, SHOWN);
  if (due.length === 0) return null;
  return (
    <section aria-labelledby="sidebar-bills" className="mt-3 flex flex-col gap-1 group-data-[collapsible=icon]:hidden">
      <div className="flex items-baseline justify-between px-3 pb-1">
        <h2 id="sidebar-bills" className="font-sans text-footnote font-semibold text-ink3">
          Upcoming bills
        </h2>
        <Link to="/recurring" className="rounded-sm text-footnote font-semibold text-link outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
          See all
        </Link>
      </div>
      <ul className="flex flex-col gap-0.5">
        {due.map((s, i) => (
          <li key={s.id}>
            <Link
              to="/recurring"
              className={cn(
                "flex items-center gap-2.5 rounded-control p-2 outline-none hover:bg-card2/60 focus-visible:ring-3 focus-visible:ring-ring/40",
                i === 0 && "bg-gradient-to-r from-hero/15 to-hero/0",
              )}
            >
              <span aria-hidden="true" className={cn("grid size-8 shrink-0 place-items-center rounded-xl", i === 0 ? "bg-hero text-on-hero" : "bg-card2 text-ink2 ring-1 ring-line2")}>
                <Receipt className="size-4" strokeWidth={2} />
              </span>
              <span className="min-w-0 flex-1">
                <span className="block truncate text-body-sm font-bold text-ink">{s.payee || "Bill"}</span>
                <span className={cn("block truncate text-caption2", i === 0 ? "text-link" : "text-ink3")}>
                  {s.nextDue ? `${shortDay(s.nextDue, today)} · ${dueDayText(s.nextDue, today)}` : ""}
                </span>
              </span>
              <span className="tabular font-display text-body-sm font-bold text-ink">{mask(formatWhole(s.amount))}</span>
            </Link>
          </li>
        ))}
      </ul>
    </section>
  );
}
