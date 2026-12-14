import { Link } from "@tanstack/react-router";
import { LogOut, MessageSquareText, Monitor, Moon, ShieldCheck, SlidersHorizontal, Sun, Tags } from "lucide-react";
import type { ReactNode } from "react";
import { isAdminRole } from "@trace/shared/admin";
import { UserAvatar } from "@/components/brand/user-avatar";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useTheme } from "@/hooks/use-theme";
import type { ThemeChoice } from "@/lib/theme-store";
import { cn } from "@/lib/utils";
import { PANEL, TEXT_LINK } from "../utils/settings-styles";
import { DeleteAccountSection } from "./delete-account-section";
import { LinkRow } from "./link-row";
import { PreferencesSection } from "./preferences-section";
import { SettingsGroup } from "./settings-group";
import { SettingsNav } from "./settings-nav";

const THEMES: { value: ThemeChoice; label: string; icon: typeof Sun }[] = [
  { value: "system", label: "System", icon: Monitor },
  { value: "light", label: "Light", icon: Sun },
  { value: "dark", label: "Dark", icon: Moon },
];

/**
 * Settings (ADR 0037, direction B): on 64rem and up a sticky section list at the left and one column of
 * panels (up to 48rem) to its right; on narrower windows the column alone. Sections: You (with `notice`, the verify-your-email
 * card the route adds); Money and plan (Plan setup lives on Plan, linked here; Categories; currency and region);
 * Notifications (`notifications`, the switches, composed in by the route since features never import each other);
 * Appearance; Bank messages (what the Android app does, nothing to set on the web); About and account (legal, Admin
 * for admins, sign out, delete account).
 */
export function SettingsPage({ notice, notifications }: { notice?: ReactNode; notifications?: ReactNode }) {
  const { user, signOut, signingOut } = useShell();
  const { choice, setTheme } = useTheme();
  return (
    <>
      <PageHeader title="Settings" subtitle="Your profile, money, notifications and look." />
      <div className="grid grid-cols-1 gap-x-8 gap-y-4.5 lg:grid-cols-[13rem_minmax(0,1fr)]">
        <SettingsNav />
        <div className="flex min-w-0 max-w-3xl flex-col gap-4.5">
          <div className="flex flex-col gap-4.5">
            <section aria-labelledby="you" className={cn(PANEL, "flex items-center gap-4 p-5")}>
              <UserAvatar name={user.name} className="size-14 text-title3" />
              <div className="min-w-0">
                <h2 id="you" tabIndex={-1} className="scroll-mt-6 truncate text-title3 outline-none">
                  {user.name}
                </h2>
                <p className="truncate text-body-sm text-ink2">{user.email}</p>
              </div>
            </section>
            {notice}
          </div>

          <SettingsGroup id="money" title="Money and plan" className="overflow-hidden">
            <div className="flex flex-col divide-y divide-line2 border-t border-line2">
              <LinkRow icon={SlidersHorizontal} to="/plan" search={{ setup: 1 }} title="Plan setup" body="Take-home pay, the split, savings accounts and your own daily amount. Opens on Plan." />
              <LinkRow icon={Tags} to="/categories" title="Categories" body="Add, rename, recolour or archive" />
            </div>
          </SettingsGroup>
          <PreferencesSection />

          {notifications}
          <div className="flex flex-col gap-4.5">
            <SettingsGroup id="appearance" title="Appearance">
              <div role="radiogroup" aria-labelledby="appearance" className="grid grid-cols-3 gap-2 px-5 pb-5">
                {THEMES.map((t) => (
                  <button
                    key={t.value}
                    type="button"
                    role="radio"
                    aria-checked={choice === t.value}
                    onClick={() => setTheme(t.value)}
                    className={cn(
                      "flex flex-col items-center gap-1.5 rounded-md p-3 text-footnote outline-none ring-1 transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
                      choice === t.value ? "bg-card2 font-semibold text-ink ring-ink/20" : "text-ink2 ring-line2 hover:bg-card2",
                    )}
                  >
                    <t.icon className="size-5" aria-hidden="true" />
                    {t.label}
                  </button>
                ))}
              </div>
            </SettingsGroup>
            <SettingsGroup id="bank-messages" title="Bank messages">
              <div className="flex items-start gap-3 px-5 pb-5">
                <MessageSquareText className="mt-0.5 size-5 shrink-0 text-ink2" aria-hidden="true" />
                <p className="text-footnote text-ink2">The Android app reads your bank texts and puts new payments in Review. Turn it on in the app under Settings, Bank messages. Nothing is read on the web.</p>
              </div>
            </SettingsGroup>
          </div>

          <div className="flex flex-col gap-4.5">
            <SettingsGroup id="about" title="About and account" className="overflow-hidden">
              <div className="flex flex-col divide-y divide-line2 border-t border-line2">
                {/* Admins only (role from the database, ADR 0021); the admin area and API check again. */}
                {isAdminRole(user.role) ? <LinkRow icon={ShieldCheck} to="/admin" title="Admin" body="App controls, unmatched messages and the record of every change" /> : null}
                <p className="flex flex-wrap gap-x-5 gap-y-1 px-5 py-4 text-subhead">
                  <Link to="/get-app" className={TEXT_LINK}>
                    Get the Android app
                  </Link>
                  <Link to="/privacy" className={TEXT_LINK}>
                    Privacy policy
                  </Link>
                  <Link to="/terms" className={TEXT_LINK}>
                    Terms
                  </Link>
                </p>
                <div className="px-5 py-4">
                  <Button variant="secondary" onClick={signOut} disabled={signingOut}>
                    <LogOut /> Sign out
                  </Button>
                </div>
              </div>
            </SettingsGroup>
            <DeleteAccountSection />
          </div>
        </div>
      </div>
    </>
  );
}
