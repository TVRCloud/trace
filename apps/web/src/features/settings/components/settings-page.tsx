import { Link } from "@tanstack/react-router";
import { ChevronRight, LogOut, Monitor, Moon, ShieldCheck, Sun, Tags } from "lucide-react";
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
import { PlanSection } from "./plan-section";
import { PreferencesSection } from "./preferences-section";
import { SpendLimitsSection } from "./spend-limits-section";

const THEMES: { value: ThemeChoice; label: string; icon: typeof Sun }[] = [
  { value: "system", label: "System", icon: Monitor },
  { value: "light", label: "Light", icon: Sun },
  { value: "dark", label: "Dark", icon: Moon },
];

/** Settings (the mobile app's Profile): who's signed in, currency and region, appearance, a link to the admin area (admins only), sign out, delete account. `notice` is an account card the route adds under the profile (verify your email). */
export function SettingsPage({ notice }: { notice?: ReactNode }) {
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
        <PreferencesSection />
        <PlanSection />
        <SpendLimitsSection />
        <Link
          to="/categories"
          className="flex items-center gap-3 rounded-xl bg-card p-5 outline-none ring-1 ring-line2 transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
        >
          <Tags className="size-5 text-link" aria-hidden="true" />
          <span className="min-w-0 flex-1">
            <span className="block text-headline">Categories</span>
            <span className="block text-footnote text-ink2">Add, rename, recolour or archive</span>
          </span>
          <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
        </Link>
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
        {/* Admins only (role from the database, ADR 0021); the admin area and API check again. */}
        {isAdminRole(user.role) ? (
          <Link
            to="/admin"
            className="flex items-center gap-3 rounded-xl bg-card p-5 outline-none ring-1 ring-line2 transition-colors hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
          >
            <ShieldCheck className="size-5 text-link" aria-hidden="true" />
            <span className="min-w-0 flex-1">
              <span className="block text-headline">Admin</span>
              <span className="block text-footnote text-ink2">App controls and the record of every change</span>
            </span>
            <ChevronRight className="size-5 text-ink3" aria-hidden="true" />
          </Link>
        ) : null}
        <div>
          <Button variant="secondary" onClick={signOut} disabled={signingOut}>
            <LogOut /> Sign out
          </Button>
        </div>
        <DeleteAccountSection />
      </div>
    </>
  );
}
