import { isAdminRole } from "@trace/shared/admin";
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
  DropdownMenuRadioGroup,
  DropdownMenuRadioItem,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { useTheme } from "@/hooks/use-theme";
import type { ThemeChoice } from "@/lib/theme-store";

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
  const { user, signOut, signingOut } = useShell();
  const { choice, setTheme } = useTheme();
  return (
    <DropdownMenu defaultOpen={defaultOpen}>
      <DropdownMenuTrigger asChild>{trigger}</DropdownMenuTrigger>
      <DropdownMenuContent side={side} align={align} className="w-[min(18rem,calc(100vw-2rem))] rounded-lg p-1.5">
        <DropdownMenuLabel className="flex items-center gap-3 p-2 font-normal">
          <UserAvatar name={user.name} />
          <span className="min-w-0">
            <span className="block truncate text-subhead text-ink">{user.name}</span>
            <span className="block truncate text-footnote text-ink2">{user.email}</span>
          </span>
        </DropdownMenuLabel>
        <DropdownMenuSeparator />
        <DropdownMenuItem asChild>
          <Link to="/settings">
            <Settings /> Settings
          </Link>
        </DropdownMenuItem>
        {isAdminRole(user.role) ? (
          <DropdownMenuItem asChild>
            <Link to="/admin">
              <ShieldCheck /> Admin
            </Link>
          </DropdownMenuItem>
        ) : null}
        <DropdownMenuSeparator />
        <DropdownMenuLabel className="text-caption text-ink3">Theme</DropdownMenuLabel>
        <DropdownMenuRadioGroup value={choice} onValueChange={(v) => setTheme(v as ThemeChoice)}>
          <DropdownMenuRadioItem value="system">
            <Monitor /> System
          </DropdownMenuRadioItem>
          <DropdownMenuRadioItem value="light">
            <Sun /> Light
          </DropdownMenuRadioItem>
          <DropdownMenuRadioItem value="dark">
            <Moon /> Dark
          </DropdownMenuRadioItem>
        </DropdownMenuRadioGroup>
        <DropdownMenuSeparator />
        <DropdownMenuItem onSelect={signOut} disabled={signingOut} variant="destructive">
          <LogOut /> Sign out
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
