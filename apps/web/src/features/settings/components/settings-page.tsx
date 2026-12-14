import { Link } from "@tanstack/react-router";
import { ChevronRight, LogOut, MessageSquareText, Monitor, Moon, ShieldCheck, SlidersHorizontal, Sun, Tags } from "lucide-react";
import type { ReactNode } from "react";
import { isAdminRole } from "@trace/shared/admin";
import { UserAvatar } from "@/components/brand/user-avatar";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useTheme } from "@/hooks/use-theme";
import type { ThemeChoice } from "@/lib/theme-store";
import { cn } from "@/lib/utils";
import { DeleteAccountSection } from "./delete-account-section";
import { PreferencesSection } from "./preferences-section";

const THEMES: { value: ThemeChoice; label: string; icon: typeof Sun }[] = [
  { value: "system", label: "System", icon: Monitor },
  { value: "light", label: "Light", icon: Sun },
  { value: "dark", label: "Dark", icon: Moon },
];

const ROW = "flex items-center gap-3 rounded-xl bg-card p-5 outline-none ring-1 ring-line2 transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * Settings in six blocks (ADR 0037): You (with `notice`, the verify-your-email card the route adds); Money and plan
 * (Plan setup lives on Plan, linked here; currency and region); Categories; Bank messages (what the Android app does,
 * nothing to set on the web); Notifications (`notifications`, the switches, composed in by the route since features never import each other); Appearance; About and account (legal, Admin for admins, sign out, delete account).
 */
export function SettingsPage({ notice, notifications }: { notice?: ReactNode; notifications?: ReactNode }) {
  const { user, signOut, signingOut } = useShell();
  const { choice, setTheme } = useTheme();
  return (
    <>
      <PageHeader title="Settings" />
      <div className="grid max-w-2xl gap-4">
        <section className="flex items-center gap-4 rounded-xl bg-card p-5 ring-1 ring-line2">
          <UserAvatar name={user.name} className="size-14 text-title3" />
          <div className="min-w-0">
            <p className="truncate text-title3">{user.name}</p>
            <p className="truncate text-body-sm text-ink2">{user.email}</p>
          </div>
        </section>
        {notice}
        <div className="grid gap-4">
          <Link to="/plan" search={{ setup: 1 }} className={ROW}>
            <SlidersHorizontal className="size-5 text-link" aria-hidden="true" />
            <span className="min-w-0 flex-1">
              <span className="block text-headline">Plan setup</span>
              <span className="block text-footnote text-ink2">Take-home pay, the split, savings accounts and your own daily amount. Opens on Plan.</span>
            </span>
            <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
          </Link>
          <PreferencesSection />
        </div>
        {notifications}
        <Link to="/categories" className={ROW}>
          <Tags className="size-5 text-link" aria-hidden="true" />
          <span className="min-w-0 flex-1">
            <span className="block text-headline">Categories</span>
            <span className="block text-footnote text-ink2">Add, rename, recolour or archive</span>
          </span>
          <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
        </Link>
        <section className="flex items-start gap-3 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="bank-messages">
          <MessageSquareText className="mt-0.5 size-5 shrink-0 text-link" aria-hidden="true" />
          <div>
            <h2 id="bank-messages" className="text-headline">
              Bank messages
            </h2>
            <p className="text-footnote text-ink2">The Android app reads your bank texts and puts new payments in Review. Turn it on in the app under Settings, Bank messages. Nothing is read on the web.</p>
          </div>
        </section>
        <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="appearance">
          <h2 id="appearance" className="text-headline">Appearance</h2>
          <div role="radiogroup" aria-labelledby="appearance" className="mt-3 grid grid-cols-3 gap-2">
            {THEMES.map((t) => (
              <button
                key={t.value}
                type="button"
                role="radio"
                aria-checked={choice === t.value}
                onClick={() => setTheme(t.value)}
                className={cn(
                  "flex flex-col items-center gap-1.5 rounded-lg p-3 text-footnote outline-none ring-1 transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
                  choice === t.value ? "bg-card2 font-semibold text-ink ring-ink/20" : "text-ink2 ring-line2 hover:bg-card2",
                )}
              >
                <t.icon className="size-5" aria-hidden="true" />
                {t.label}
              </button>
            ))}
          </div>
        </section>
        <section className="flex flex-col gap-2" aria-labelledby="about">
          <h2 id="about" className="px-1 text-headline">
            About and account
          </h2>
          {/* Admins only (role from the database, ADR 0021); the admin area and API check again. */}
          {isAdminRole(user.role) ? (
            <Link to="/admin" className={ROW}>
              <ShieldCheck className="size-5 text-link" aria-hidden="true" />
              <span className="min-w-0 flex-1">
                <span className="block text-headline">Admin</span>
                <span className="block text-footnote text-ink2">App controls, unmatched messages and the record of every change</span>
              </span>
              <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
            </Link>
          ) : null}
          <p className="flex flex-wrap gap-x-4 gap-y-1 px-1 text-subhead">
            <Link to="/get-app" className="text-link hover:underline">
              Get the Android app
            </Link>
            <Link to="/privacy" className="text-link hover:underline">
              Privacy policy
            </Link>
            <Link to="/terms" className="text-link hover:underline">
              Terms
            </Link>
          </p>
          <div className="mt-1">
            <Button variant="secondary" onClick={signOut} disabled={signingOut}>
              <LogOut /> Sign out
            </Button>
          </div>
          <DeleteAccountSection />
        </section>
      </div>
    </>
  );
}
