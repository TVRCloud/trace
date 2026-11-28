import { LogOut, Monitor, Moon, Sun } from "lucide-react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { PageHeader } from "@/components/layout/page-header";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { useTheme } from "@/hooks/use-theme";
import type { ThemeChoice } from "@/lib/theme-store";
import { cn } from "@/lib/utils";
import { AppControls } from "./app-controls";

const THEMES: { value: ThemeChoice; label: string; icon: typeof Sun }[] = [
  { value: "system", label: "System", icon: Monitor },
  { value: "light", label: "Light", icon: Sun },
  { value: "dark", label: "Dark", icon: Moon },
];

/** Settings (the mobile app's Profile): who's signed in, appearance, app controls (admins only), sign out. */
export function SettingsPage() {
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
        {/* Admins only (role from the database, ADR 0020); the API enforces it too. */}
        {(user as { role?: string }).role === "admin" ? <AppControls /> : null}
        <div>
          <Button variant="secondary" onClick={signOut} disabled={signingOut}>
            <LogOut /> Sign out
          </Button>
        </div>
      </div>
    </>
  );
}
