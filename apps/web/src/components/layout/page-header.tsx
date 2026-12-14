import { Link, type LinkProps } from "@tanstack/react-router";
import { ChevronLeft, Menu } from "lucide-react";
import type { ReactNode } from "react";
import { HEADER_BUTTON } from "@/components/layout/header-button";
import { NotificationsBell } from "@/components/navigation/notifications-bell";
import { useSidebar } from "@/components/ui/sidebar";

const ROUND = HEADER_BUTTON;

/** The phone's way into the sidebar sheet (everything the bottom bar doesn't carry); not shown from 48rem, where the sidebar is on screen. */
function MenuButton() {
  const { setOpenMobile } = useSidebar();
  return (
    <button type="button" onClick={() => setOpenMobile(true)} aria-label="Open menu" className={`${ROUND} md:hidden`}>
      <Menu className="size-5" strokeWidth={1.9} aria-hidden="true" />
    </button>
  );
}

/**
 * Top of every signed-in page: an optional eyebrow line (the date, say), the page title in Bricolage, an optional
 * one-line subtitle, and at the trailing edge the page's actions (a period picker, a main button), then the
 * notifications bell, then, on phones, the menu button. Below 48rem the bell and menu button stay at the top trailing
 * edge and the actions drop to their own full-width row under the title (wrapping, never overflowing). A pushed page passes `back`: a round chevron at the leading
 * edge that goes to the page it was opened from.
 */
export function PageHeader({
  title,
  eyebrow,
  subtitle,
  actions,
  back,
}: {
  title: string;
  eyebrow?: string;
  subtitle?: string;
  actions?: ReactNode;
  back?: { to: LinkProps["to"]; label: string };
}) {
  return (
    <header className="flex flex-wrap items-center gap-x-4 gap-y-3 pt-[max(env(safe-area-inset-top),1rem)] pb-5 md:pt-6 md:pb-6">
      {back ? (
        <Link to={back.to} aria-label={back.label} className={ROUND}>
          <ChevronLeft className="size-5.5" strokeWidth={2.1} aria-hidden="true" />
        </Link>
      ) : null}
      <div className="order-3 min-w-0 basis-full md:order-none md:flex-1 md:basis-0">
        {eyebrow ? <p className="text-body-sm text-ink2">{eyebrow}</p> : null}
        <h1 className="text-large-title">{title}</h1>
        {subtitle ? <p className="mt-1 text-body-sm text-ink2">{subtitle}</p> : null}
      </div>
      {actions ? (
        <div className="order-4 hidden basis-full flex-wrap items-center gap-2 has-[:not(:empty)]:flex md:order-none md:basis-auto md:shrink-0 md:flex-nowrap">{actions}</div>
      ) : null}
      <div className="order-2 ml-auto flex shrink-0 items-center gap-2 md:order-none md:ml-0">
        <NotificationsBell className={ROUND} />
        <MenuButton />
      </div>
    </header>
  );
}
