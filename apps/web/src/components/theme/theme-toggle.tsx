import { Monitor, Moon, Sun } from "lucide-react";
import { useTheme } from "@/hooks/use-theme";
import type { ThemeChoice } from "@/lib/theme-store";
import { Button } from "@/components/ui/button";

const next: Record<ThemeChoice, ThemeChoice> = { system: "light", light: "dark", dark: "system" };
const label: Record<ThemeChoice, string> = { system: "Theme: system", light: "Theme: light", dark: "Theme: dark" };

/** Cycles system → light → dark. The icon shows the current choice. */
export function ThemeToggle() {
  const { choice, setTheme } = useTheme();
  const Icon = choice === "light" ? Sun : choice === "dark" ? Moon : Monitor;
  return (
    <Button variant="ghost" size="icon" onClick={() => setTheme(next[choice])} aria-label={`${label[choice]}. Change theme`} title={label[choice]}>
      <Icon />
    </Button>
  );
}
