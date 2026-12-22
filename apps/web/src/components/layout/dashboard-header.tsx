import { searchShortcut } from "@/utils/shortcut";
import { CalendarDays, ChevronDown, Search } from "lucide-react";
import { type ReactNode, useRef } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import { NotificationsBell } from "@/components/navigation/notifications-bell";
import { UserMenuTrigger } from "@/components/navigation/user-menu-trigger";
import { useMorphProgress } from "@/hooks/use-morph-progress";

const CHIP = "morph-chip flex h-11 items-center gap-2 rounded-control text-footnote font-semibold text-ink ring-1 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * Home's header: one element that morphs into the compact bar as the page scrolls (design.md, Home header). It is
 * `position: sticky` with a negative `top`, so it slides up until only its bottom row is pinned; its own height never
 * changes, so nothing below it moves. The top part (spacing and the date) scrolls away; the bottom row holds the
 * greeting (an h1 that scales down), the search button (its label fades, it keeps one button), the bell and the
 * account. The summary hangs under the greeting and fades. `useMorphProgress` writes `--p` (0 to 1) on the header and
 * the CSS (`.morph-header` in index.css) does the rest, so there is one set of controls and no re-render per frame.
 * `summary` is a ReactNode so a page can hold its height while the figures behind it load.
 */
export function DashboardHeader({ title, summary, dateText }: { title: string; summary: ReactNode; dateText: string }) {
  const { user, openSearch } = useShell();
  const header = useRef<HTMLElement>(null);
  const top = useRef<HTMLDivElement>(null);
  useMorphProgress(header, top);
  return (
    <header ref={header} className="morph-header pb-4">
      <div ref={top} className="h-[calc(var(--bar-top)+2.25rem)]" aria-hidden="true" />
      <div className="morph-row relative isolate flex h-14 items-center gap-2.5">
        <div aria-hidden="true" className="morph-bg" />
        <div className="relative h-full min-w-0 flex-1">
          <h1 className="morph-greeting absolute top-1/2 left-0 -mt-[0.85rem] truncate text-headline font-extrabold">{title}</h1>
          <p className="morph-summary absolute top-[calc(50%+0.9rem)] left-0 hidden max-w-full truncate text-footnote text-ink2 sm:block">{summary}</p>
        </div>
        <button type="button" onClick={openSearch} aria-label="Search" aria-keyshortcuts="Meta+K Control+K" className={`${CHIP} morph-search shrink-0 justify-center overflow-hidden text-ink3`}>
          <Search className="size-5 shrink-0 text-ink" strokeWidth={2} aria-hidden="true" />
          <span className="morph-fade -ml-0.5 hidden min-w-0 flex-1 truncate text-left font-normal sm:block">Search payments, accounts, categories</span>
          <kbd className="morph-fade hidden rounded-md px-1.5 text-caption2 font-sans ring-1 ring-line md:inline [@media(pointer:coarse)]:hidden">{searchShortcut()}</kbd>
        </button>
        <span className={`${CHIP} morph-date hidden shrink-0 overflow-hidden whitespace-nowrap sm:flex`}>
          <CalendarDays className="size-4 shrink-0 text-ink2" strokeWidth={2} aria-hidden="true" />
          {dateText}
        </span>
        <NotificationsBell className="morph-chip size-11 shrink-0 rounded-control ring-1 hover:bg-card2" />
        <UserMenuTrigger
          side="bottom"
          align="end"
          trigger={
            <button type="button" aria-label={`Account menu: ${user.name || user.email}. Settings, theme, sign out`} className={`${CHIP} shrink-0 gap-2.5 py-0 pr-1 pl-1`}>
              <UserAvatar name={user.name} className="size-[2.125rem] rounded-xl bg-gradient-to-br from-ember-start to-ember-end text-footnote font-extrabold text-on-hero ring-0" />
              <span className="morph-name hidden overflow-hidden text-left leading-tight lg:grid">
                <span className="max-w-[9rem] truncate text-footnote font-bold">{user.name || "Account"}</span>
                <span className="text-caption2 font-normal text-ink3">Settings</span>
              </span>
              <ChevronDown className="morph-chevron hidden size-4 overflow-hidden text-ink3 lg:block" aria-hidden="true" />
            </button>
          }
        />
      </div>
    </header>
  );
}
