import { Search } from "lucide-react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { MenuButton } from "@/components/layout/menu-button";
import { useShell } from "@/components/layout/shell-context";
import { NotificationsBell } from "@/components/navigation/notifications-bell";
import { UserMenuTrigger } from "@/components/navigation/user-menu-trigger";
import { cn } from "@/lib/utils";

const ICON_BUTTON = "grid size-11 shrink-0 place-items-center rounded-control text-ink outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * The compact bar Home's header turns into once the greeting has scrolled away. The wrapper is `sticky top-0` with zero
 * height, as the first child of the page: it takes no room (no layout shift), sticks to the top of the content column
 * (so the sidebar and the page padding are respected with no calc) and holds the bar, which is absolutely placed in it.
 * While `shown` is false the bar is `inert` and `aria-hidden` (one set of controls at a time) and sits 0.25rem up, a little
 * smaller and transparent; the global reduced-motion rule makes the swap instant.
 */
export function CompactHeader({ title, shown }: { title: string; shown: boolean }) {
  const { user, openSearch } = useShell();
  return (
    <div className="sticky top-0 z-30 h-0">
      <div
        inert={!shown}
        aria-hidden={!shown}
        data-shown={shown}
        className={cn(
          "absolute inset-x-0 top-[max(env(safe-area-inset-top),0.75rem)] flex h-14 items-center gap-1.5 rounded-panel bg-card/80 px-2 shadow-[0_0.5rem_1.5rem_-0.5rem_var(--t-panel-shadow)] ring-1 ring-line2 backdrop-blur-xl backdrop-saturate-150 transition-[opacity,translate,scale] duration-200 ease-settle",
          shown ? "translate-y-0 scale-100 opacity-100" : "pointer-events-none -translate-y-1 scale-[0.98] opacity-0",
        )}
      >
        <MenuButton className="rounded-control ring-0" />
        <p className="min-w-0 flex-1 truncate px-2 text-headline font-bold">{title}</p>
        <button type="button" onClick={openSearch} aria-label="Search" aria-keyshortcuts="Meta+K Control+K" className={ICON_BUTTON}>
          <Search className="size-5" strokeWidth={2} aria-hidden="true" />
        </button>
        <NotificationsBell className="size-11 shrink-0 rounded-control hover:bg-card2" />
        <UserMenuTrigger
          side="bottom"
          align="end"
          trigger={
            <button type="button" aria-label={`Account menu: ${user.name || user.email}. Settings, theme, sign out`} className={ICON_BUTTON}>
              <UserAvatar name={user.name} className="size-[2.125rem] rounded-xl bg-gradient-to-br from-ember-start to-ember-end text-footnote font-extrabold text-on-hero ring-0" />
            </button>
          }
        />
      </div>
    </div>
  );
}
