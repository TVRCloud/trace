import { Link } from "@tanstack/react-router";
import { LogOut, Monitor, Moon, Settings, Sun, ShieldCheck } from "lucide-react";
import type { ReactNode } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { Segmented } from "@/components/ui/segmented";
import { cn } from "@/lib/utils";
import { useTheme } from "@/hooks/use-theme";
import type { ThemeChoice } from "@/lib/theme-store";

const ROW = "min-h-9 gap-2.5 rounded-control px-2.5 py-1.5 text-subhead pointer-coarse:min-h-11 [&_svg:not([class*='size-'])]:size-4";

const THEMES: { value: ThemeChoice; label: string; icon: ReactNode }[] = [
  { value: "system", label: "System", icon: <Monitor /> },
  { value: "light", label: "Light", icon: <Sun /> },
  { value: "dark", label: "Dark", icon: <Moon /> },
];

/** Account menu: who's signed in, Settings, theme, sign out. `trigger` is the element that opens it. */
export function UserMenu({
  trigger,
  side = "bottom",
  align = "end",
  defaultOpen = false,
}: {
  trigger: ReactNode;
  side?: "top" | "bottom" | "right";
  align?: "start" | "end";
  defaultOpen?: boolean;
}) {
  const { user, signOut, signingOut, isAdmin } = useShell();
  const { choice, setTheme } = useTheme();
  return (
    <DropdownMenu defaultOpen={defaultOpen}>
      <DropdownMenuTrigger asChild>{trigger}</DropdownMenuTrigger>
      <DropdownMenuContent side={side} align={align} className="w-[min(16rem,calc(100vw-2rem))] rounded-lg p-1">
        <DropdownMenuLabel className="flex items-center gap-2.5 px-2.5 py-2 font-normal">
          <UserAvatar name={user.name} className="size-8" />
          <span className="min-w-0">
            <span className="block truncate text-subhead font-semibold text-ink">{user.name}</span>
            <span className="block truncate text-caption text-ink3">{user.email}</span>
          </span>
        </DropdownMenuLabel>
        <DropdownMenuSeparator className="my-1" />
        <DropdownMenuItem asChild className={ROW}>
          <Link to="/settings">
            <Settings /> Settings
          </Link>
        </DropdownMenuItem>
        {isAdmin ? (
          <DropdownMenuItem asChild className={ROW}>
            <Link to="/admin">
              <ShieldCheck /> Admin
            </Link>
          </DropdownMenuItem>
        ) : null}
        {/* Not a closing row: a theme change keeps the menu open. Arrow keys on the row itself step the choice. */}
        <DropdownMenuItem
          className={cn(ROW, "justify-between focus:bg-transparent")}
          onSelect={(e) => e.preventDefault()}
          onKeyDown={(e) => {
            const step = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
            if (!step || e.target !== e.currentTarget) return;
            e.preventDefault();
            e.stopPropagation();
            setTheme(THEMES[(THEMES.findIndex((t) => t.value === choice) + step + THEMES.length) % THEMES.length]!.value);
          }}
        >
          <span>Theme</span>
          <Segmented label="Theme" size="xs" iconOnly value={choice} options={THEMES} onChange={setTheme} />
        </DropdownMenuItem>
        <DropdownMenuSeparator className="my-1" />
        <DropdownMenuItem onSelect={signOut} disabled={signingOut} variant="destructive" className={ROW}>
          <LogOut /> Sign out
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
