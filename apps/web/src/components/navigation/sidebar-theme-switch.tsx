import { Moon, Sun } from "lucide-react";
import { useTheme } from "@/hooks/use-theme";
import { cn } from "@/lib/utils";

const OPTIONS = [
  { value: "light", label: "Light", icon: Sun },
  { value: "dark", label: "Dark", icon: Moon },
] as const;

/** The Light / Dark switch at the foot of the sidebar (Home redesign). "System" stays in the account menu; it shows here as whichever is on screen. Not on the rail. */
export function SidebarThemeSwitch() {
  const { resolved, setTheme } = useTheme();
  return (
    <div role="group" aria-label="Theme" className="flex gap-1 rounded-control bg-card p-1 ring-1 ring-line2 group-data-[collapsible=icon]:hidden">
      {OPTIONS.map(({ value, label, icon: Icon }) => (
        <button
          key={value}
          type="button"
          aria-pressed={resolved === value}
          onClick={() => setTheme(value)}
          className={cn(
            "flex flex-1 items-center justify-center gap-1.5 rounded-[0.625rem] py-2 text-footnote font-bold outline-none focus-visible:ring-3 focus-visible:ring-ring/40",
            resolved === value ? "bg-card2 text-ink" : "text-ink3 hover:text-ink",
          )}
        >
          <Icon className="size-3.5" strokeWidth={2} aria-hidden="true" />
          {label}
        </button>
      ))}
    </div>
  );
}
