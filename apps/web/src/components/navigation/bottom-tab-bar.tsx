import { Link, useRouterState } from "@tanstack/react-router";
import { Plus } from "lucide-react";
import { useShell } from "@/components/layout/shell-context";
import { cn } from "@/lib/utils";
import { NAV_ITEMS } from "./nav-items";

/**
 * Phone- and tablet-sized windows (under 1024 px): the mobile app's floating
 * glass tab bar with the round New entry button beside it, so the web app on
 * a phone feels like the app, not a squeezed dashboard. The pill slides to
 * the active tab; four tabs (ADR 0037).
 */
export function BottomTabBar() {
  const { openNewEntry, reviewCount } = useShell();
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const active = NAV_ITEMS.findIndex((t) => pathname === t.to || pathname.startsWith(`${t.to}/`) || (t.to === "/transactions" && pathname === "/review"));
  const n = NAV_ITEMS.length;

  return (
    <nav
      aria-label="Main"
      className="fixed inset-x-0 bottom-0 z-30 flex justify-center px-4 pb-[max(env(safe-area-inset-bottom),0.625rem)] lg:hidden"
    >
      <div className="flex w-full max-w-md items-center gap-3">
        <div className="relative flex-1 rounded-full bg-card/62 p-[0.3125rem] shadow-[0_0.875rem_2.25rem_-0.75rem_rgb(0_0_0/0.25)] ring-1 ring-white/60 backdrop-blur-xl backdrop-saturate-150 dark:bg-card/50 dark:shadow-none dark:ring-white/10">
          {active >= 0 && (
            <span
              aria-hidden="true"
              className="absolute inset-y-[0.3125rem] left-[0.3125rem] rounded-full bg-ink/8 transition-transform duration-300 ease-settle dark:bg-ink/14"
              style={{ width: `calc((100% - 0.625rem) / ${n})`, transform: `translateX(${active * 100}%)` }}
            />
          )}
          <ul className="relative grid h-[3.375rem]" style={{ gridTemplateColumns: `repeat(${n}, minmax(0, 1fr))` }}>
            {NAV_ITEMS.map((tab, i) => {
              const selected = i === active;
              const badge = tab.to === "/transactions" && reviewCount > 0 ? Math.min(reviewCount, 99) : 0;
              return (
                <li key={tab.to} className="flex">
                  <Link
                    to={tab.to}
                    aria-current={selected ? "page" : undefined}
                    aria-label={badge ? `${tab.label}, ${badge} to review` : tab.label}
                    className={cn(
                      "flex flex-1 flex-col items-center justify-center gap-0.5 rounded-full outline-none transition-transform active:scale-[0.92] focus-visible:ring-3 focus-visible:ring-ring/40",
                      selected ? "text-ink" : "text-ink2",
                    )}
                  >
                    <span className="relative">
                      <tab.icon className={cn("size-6", selected ? "stroke-[2.4]" : "stroke-[1.9]")} aria-hidden="true" />
                      {badge ? (
                        <span className="absolute -top-1 -right-2.5 grid h-4 min-w-4 place-items-center rounded-full bg-expense px-1 text-caption2 leading-none font-semibold text-white">
                          {badge}
                        </span>
                      ) : null}
                    </span>
                    <span className={cn("text-caption2 leading-tight", selected ? "font-semibold" : "font-medium")}>{tab.label}</span>
                  </Link>
                </li>
              );
            })}
          </ul>
        </div>
        <button
          type="button"
          onClick={() => openNewEntry()}
          aria-label="New entry"
          className="grid size-16 shrink-0 place-items-center rounded-full bg-primary text-primary-foreground shadow-[0_0.875rem_2.25rem_-0.75rem_rgb(0_0_0/0.35)] outline-none transition-transform active:scale-90 focus-visible:ring-3 focus-visible:ring-ring/40 dark:shadow-none dark:ring-1 dark:ring-white/10"
        >
          <Plus className="size-7 stroke-[2.4]" aria-hidden="true" />
        </button>
      </div>
    </nav>
  );
}
