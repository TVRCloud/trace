import { Link, type LinkProps } from "@tanstack/react-router";
import { ChevronDown, ChevronLeft, Plus } from "lucide-react";
import type { ReactNode, Ref } from "react";
import { HEADER_BUTTON } from "@/components/layout/header-button";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import { UserMenuTrigger } from "@/components/navigation/user-menu-trigger";
import { HideBalanceButton } from "@/components/layout/hide-balance-button";
import { NotificationsBell } from "@/components/navigation/notifications-bell";
import { Button } from "@/components/ui/button";
import { EMBER_BUTTON } from "@/components/ui/ember-button";
import { cn } from "@/lib/utils";

const ROUND = HEADER_BUTTON;

/** The header's three layouts, by the header's own width (a container query, so an expanded sidebar counts): phone, stacked (actions under the title) and single row. */
const PHONE_AREAS = "[grid-template-areas:'back_._compact_bar'_'title_title_title_title'_'actions_actions_actions_actions']";
const STACKED_AREAS = "@2xl:[grid-template-areas:'back_title_title_bar'_'actions_actions_actions_actions']";
const SINGLE_AREAS = {
  normal: "@3xl:[grid-template-areas:'back_title_actions_bar']",
  wide: "@5xl:[grid-template-areas:'back_title_actions_bar']",
} as const;
const SINGLE_GROUP = {
  normal: "@3xl:has-[:not(:empty)]:mt-0 @3xl:justify-end",
  wide: "@5xl:has-[:not(:empty)]:mt-0 @5xl:justify-end",
} as const;

/**
 * Top of every signed-in page: an optional eyebrow line (the date, say), the page title in Bricolage, an optional
 * one-line subtitle, the page's actions, the notifications bell, then the account menu button (avatar and chevron, the name from 64rem, as on Home).
 *
 * Three layouts, chosen by the header's own width (container queries, so an expanded sidebar counts):
 * - Under 42rem (phone): row one is the back chevron (if any) and, at the trailing edge, `compact` (icon actions: the
 *   labels of `HeaderAction` fold away), the bell and the account avatar; the title takes the next row whole; `actions`
 *   (a period stepper, a toggle) take a row of their own under it.
 * - From 42rem, stacked: title block full width with the bell, then one row under it holding `actions` and `compact`
 *   (labels back). The title is never squeezed into a narrow column.
 * - Single row from 48rem (or 64rem with `wide`, for Plan's stepper and two buttons): title, then the actions, then the
 *   bell. Those widths leave the title at least 20rem.
 * A pushed page passes `back`: a round chevron at the leading edge that goes to the page it was opened from.
 * `money` (off by default) adds the Hide balance eye beside the bell: set it on every page that shows amounts, so the eye
 * sits in the same place on each of them.
 * `showNewEntry` (on by default) adds an ember "New entry" button beside the bell from 48rem (`md`); phones have the bottom bar's + button. It opens the shell's one New entry dialog. The admin console turns it off.
 * `compactSlot` receives the element a portal may fill with compact actions (the admin console's pages).
 */
export function PageHeader({
  title,
  eyebrow,
  subtitle,
  actions,
  compact,
  compactSlot,
  wide = false,
  money = false,
  showNewEntry = true,
  back,
}: {
  title: string;
  eyebrow?: string;
  subtitle?: string;
  actions?: ReactNode;
  compact?: ReactNode;
  compactSlot?: Ref<HTMLDivElement>;
  wide?: boolean;
  money?: boolean;
  showNewEntry?: boolean;
  back?: { to: LinkProps["to"]; label: string };
}) {
  const { user, openNewEntry } = useShell();
  const mode = wide ? "wide" : "normal";
  const hasGroup = !!(actions || compact || compactSlot);
  return (
    // The header is the query container; a container cannot query itself, so the grid is its child.
    <header className="@container pt-[max(env(safe-area-inset-top),1rem)] pb-5 md:pt-6 md:pb-6">
    <div className={cn("grid grid-cols-[auto_minmax(0,1fr)_auto_auto] items-center gap-x-2 @2xl:gap-x-4", PHONE_AREAS, STACKED_AREAS, SINGLE_AREAS[mode])}>
        {back ? (
          <Link to={back.to} aria-label={back.label} className={cn(ROUND, "[grid-area:back]")}>
            <ChevronLeft className="size-5.5" strokeWidth={2.1} aria-hidden="true" />
          </Link>
        ) : null}
        <div className="mt-3 min-w-0 [grid-area:title] @2xl:mt-0">
          {eyebrow ? <p className="text-body-sm text-ink2">{eyebrow}</p> : null}
          <h1 className="text-title1">{title}</h1>
          {subtitle ? <p className="mt-1 text-body-sm text-ink2">{subtitle}</p> : null}
        </div>
        {hasGroup ? (
          <div className={cn("hidden has-[:not(:empty)]:contents @2xl:has-[:not(:empty)]:mt-3 @2xl:has-[:not(:empty)]:flex @2xl:flex-wrap @2xl:items-center @2xl:gap-2 @2xl:[grid-area:actions]", SINGLE_GROUP[mode])}>
            {actions ? <div className="mt-3 flex flex-wrap items-center gap-2 [grid-area:actions] @2xl:mt-0 @2xl:[grid-area:auto]">{actions}</div> : null}
            {compact || compactSlot ? (
              <div ref={compactSlot} className="flex items-center gap-2 [grid-area:compact] empty:hidden @2xl:[grid-area:auto]">
                {compact}
              </div>
            ) : null}
          </div>
        ) : null}
        <div className="flex shrink-0 items-center gap-2 justify-self-end [grid-area:bar]">
          {showNewEntry ? (
            <Button type="button" variant="ghost" className={cn(EMBER_BUTTON, "hidden md:inline-flex")} onClick={() => openNewEntry()}>
              <Plus className="size-4.5" strokeWidth={2.4} aria-hidden="true" />
              New entry
            </Button>
          ) : null}
          {money ? <HideBalanceButton /> : null}
          <NotificationsBell className={ROUND} />
          <UserMenuTrigger
            side="bottom"
            align="end"
            trigger={
              <button type="button" aria-label={`Account menu: ${user.name || user.email}. Settings, theme, sign out`} className={cn(ROUND, "flex w-auto items-center gap-2 px-1 lg:pr-2")}>
                <UserAvatar name={user.name} className="size-[2.125rem] rounded-xl bg-gradient-to-br from-ember-start to-ember-end text-footnote font-extrabold text-on-hero ring-0" />
                <span className="hidden text-left leading-tight lg:grid">
                  <span className="max-w-[9rem] truncate text-footnote font-bold">{user.name || "Account"}</span>
                  <span className="text-caption2 font-normal text-ink3">Settings</span>
                </span>
                <ChevronDown className="hidden size-4 text-ink3 lg:block" aria-hidden="true" />
              </button>
            }
          />
        </div>
    </div>
    </header>
  );
}
