// Light / dark / system theme state. index.html applies the stored choice
// before first paint (no flash); this store keeps it in sync afterwards.
// Plain module state, read by React through hooks/use-theme.ts.

export type ThemeChoice = "system" | "light" | "dark";

const KEY = "trace-theme";
const listeners = new Set<() => void>();
const media = () => window.matchMedia("(prefers-color-scheme: dark)");

function stored(): ThemeChoice {
  try {
    const value = localStorage.getItem(KEY);
    return value === "light" || value === "dark" ? value : "system";
  } catch {
    return "system";
  }
}

let choice: ThemeChoice = typeof window === "undefined" ? "system" : stored();

export function prefersDark(): boolean {
  return typeof window !== "undefined" && media().matches;
}

export function resolveTheme(value: ThemeChoice): "light" | "dark" {
  return value === "system" ? (prefersDark() ? "dark" : "light") : value;
}

function apply() {
  const dark = resolveTheme(choice) === "dark";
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

export function getTheme(): ThemeChoice {
  return choice;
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

export function subscribeTheme(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}
