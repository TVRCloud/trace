import { Link, type LinkProps } from "@tanstack/react-router";
import { ChevronLeft } from "lucide-react";
import type { ReactNode } from "react";
import { HeaderCapsule } from "@/components/navigation/header-capsule";

/**
 * Top of every signed-in page: a large title (the mobile app's large-title look). A pushed page passes `back`: a
 * round chevron at the leading edge, 44 px, that goes to the page it was opened from. The page's actions sit at the
 * trailing edge. Under 1024 px the account avatar rides in a trailing capsule (on desktop it's in the sidebar) and
 * the title drops to its own line below, as in the app.
 */
export function PageHeader({
  title,
  subtitle,
  actions,
  back,
}: {
  title: string;
  subtitle?: string;
  actions?: ReactNode;
  back?: { to: LinkProps["to"]; label: string };
}) {
  return (
    <header className="flex flex-wrap items-start gap-x-4 gap-y-3 pt-[max(env(safe-area-inset-top),1rem)] pb-6 lg:flex-nowrap lg:items-center lg:pt-8">
      {back ? (
        <Link
          to={back.to}
          aria-label={back.label}
          className="order-1 grid size-11 shrink-0 place-items-center rounded-full bg-card text-ink ring-1 ring-line2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
        >
          <ChevronLeft className="size-5.5" strokeWidth={2.1} aria-hidden="true" />
        </Link>
      ) : null}
      {actions ? <div className="order-2 ml-auto flex shrink-0 items-center gap-2 lg:order-4 lg:ml-0">{actions}</div> : null}
      <div className={`order-3 shrink-0 lg:hidden ${actions ? "" : "ml-auto"}`}>
        <HeaderCapsule />
      </div>
      <div className="order-4 min-w-0 basis-full lg:order-3 lg:flex-1 lg:basis-0">
        <h1 className="text-large-title lg:text-title1">{title}</h1>
        {subtitle ? <p className="mt-1 text-body-sm text-ink2">{subtitle}</p> : null}
      </div>
    </header>
  );
}
