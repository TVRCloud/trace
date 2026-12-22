import { searchShortcut } from "@/utils/shortcut";
import { CalendarDays, ChevronDown, Search } from "lucide-react";
import type { ReactNode } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { MenuButton } from "@/components/layout/menu-button";
import { useShell } from "@/components/layout/shell-context";
import { NotificationsBell } from "@/components/navigation/notifications-bell";
import { UserMenuTrigger } from "@/components/navigation/user-menu-trigger";

const CHIP = "flex h-11 items-center gap-2 rounded-control bg-card px-3 text-footnote font-semibold text-ink ring-1 ring-line2 outline-none focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * The dashboard's header row (Home redesign): the greeting with a one-line summary, a search field that opens the
 * command palette, the date, the notifications bell and the account (avatar, name; it opens the account menu: Settings,
 * theme, sign out). It wraps on narrow windows; on phones the menu button leads the row and the name folds away.
 * `summary` is a ReactNode so a page can hold its height while the figures behind it load.
 */
export function DashboardHeader({ title, summary, dateText }: { title: string; summary: ReactNode; dateText: string }) {
  const { user, openSearch } = useShell();
  return (
    <header className="flex flex-wrap items-center gap-2.5 pt-[max(env(safe-area-inset-top),1rem)] pb-4 md:pt-6">
      <MenuButton className="rounded-control" />
      <div className="min-w-0 flex-1 basis-[min(100%,20rem)]">
        <h1 className="text-title1 font-extrabold">{title}</h1>
        <p className="mt-0.5 text-footnote text-ink2">{summary}</p>
      </div>
      <button type="button" onClick={openSearch} aria-keyshortcuts="Meta+K Control+K" className={`${CHIP} min-w-0 flex-1 basis-[12rem] text-ink3 hover:bg-card2 md:max-w-[19rem]`}>
        <Search className="size-4 shrink-0" strokeWidth={2} aria-hidden="true" />
        <span className="min-w-0 flex-1 truncate text-left font-normal">Search payments, accounts, categories</span>
        <kbd className="rounded-md px-1.5 text-caption2 font-sans ring-1 ring-line">{searchShortcut()}</kbd>
      </button>
      <span className={`${CHIP} hidden sm:flex`}>
        <CalendarDays className="size-4 shrink-0 text-ink2" strokeWidth={2} aria-hidden="true" />
        {dateText}
      </span>
      <NotificationsBell className="size-11 shrink-0 rounded-control bg-card ring-1 ring-line2 hover:bg-card2" />
      <UserMenuTrigger
        side="bottom"
        align="end"
        trigger={
          <button type="button" aria-label={`Account menu: ${user.name || user.email}. Settings, theme, sign out`} className={`${CHIP} gap-2.5 py-0 pr-2.5 pl-1`}>
            <UserAvatar name={user.name} className="size-[2.125rem] rounded-xl bg-gradient-to-br from-ember-start to-ember-end text-footnote font-extrabold text-on-hero ring-0" />
            <span className="hidden text-left leading-tight lg:grid">
              <span className="max-w-[9rem] truncate text-footnote font-bold">{user.name || "Account"}</span>
              <span className="text-caption2 font-normal text-ink3">Settings</span>
            </span>
            <ChevronDown className="size-4 text-ink3" aria-hidden="true" />
          </button>
        }
      />
    </header>
  );
}
