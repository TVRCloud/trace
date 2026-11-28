import type { ReactNode } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { UserMenuTrigger } from "@/components/navigation/user-menu-trigger";
import { useShell } from "./shell-context";

/**
 * Top of every signed-in page: a large title (the mobile app's large-title
 * look) with the page's actions on the right. On phone-sized windows the
 * account avatar sits at the end, as in the app; on desktop it's in the sidebar.
 */
export function PageHeader({ title, subtitle, actions }: { title: string; subtitle?: string; actions?: ReactNode }) {
  const { user } = useShell();
  return (
    <header className="flex items-start justify-between gap-4 pt-[max(env(safe-area-inset-top),1rem)] pb-6 lg:pt-8">
      <div className="min-w-0">
        <h1 className="text-large-title lg:text-title1">{title}</h1>
        {subtitle ? <p className="mt-1 text-body-sm text-ink2">{subtitle}</p> : null}
      </div>
      <div className="flex shrink-0 items-center gap-2">
        {actions}
        <div className="lg:hidden">
          <UserMenuTrigger
            trigger={
              <button type="button" aria-label="Account" className="rounded-full outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
                <UserAvatar name={user.name} className="size-11" />
              </button>
            }
          />
        </div>
      </div>
    </header>
  );
}
