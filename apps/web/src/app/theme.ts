import { useSyncExternalStore } from "react";

// Light / dark / system. index.html applies the stored choice before first
// paint (no flash); this module keeps it in sync afterwards.

export type ThemeChoice = "system" | "light" | "dark";
const KEY = "trace-theme";
const media = () => window.matchMedia("(prefers-color-scheme: dark)");

function stored(): ThemeChoice {
  try {
    const value = localStorage.getItem(KEY);
    return value === "light" || value === "dark" ? value : "system";
  } catch {
    return "system";
  }
}

const listeners = new Set<() => void>();
let choice: ThemeChoice = typeof window === "undefined" ? "system" : stored();

function apply() {
  const dark = choice === "dark" || (choice === "system" && media().matches);
  document.documentElement.classList.toggle("dark", dark);
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", dark ? "#101011" : "#F4F4F2");
}

if (typeof window !== "undefined") {
  media().addEventListener("change", () => {
    if (choice === "system") {
      apply();
      listeners.forEach((l) => l());
    }
  });
}

export function setTheme(next: ThemeChoice) {
  choice = next;
  try {
    if (next === "system") localStorage.removeItem(KEY);
    else localStorage.setItem(KEY, next);
  } catch {
    // Private mode or blocked storage: the choice lasts for this page only.
  }
  apply();
  listeners.forEach((l) => l());
}

/** The current choice and whether dark is showing. */
export function useTheme() {
  const current = useSyncExternalStore(
    (cb) => {
      listeners.add(cb);
      return () => listeners.delete(cb);
    },
    () => choice,
  );
  const resolved: "light" | "dark" =
    current === "system" ? (typeof window !== "undefined" && media().matches ? "dark" : "light") : current;
  return { choice: current, resolved, setTheme };
}
