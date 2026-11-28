import { useState } from "react";

const KEY = "trace.overviewPeriod";

/** Week or Month on the hero, remembered on this device (old pref.overviewMonth); Week by default. */
export function usePeriodChoice() {
  const [period, setPeriod] = useState<"week" | "month">(() => {
    try {
      return localStorage.getItem(KEY) === "month" ? "month" : "week";
    } catch {
      return "week";
    }
  });
  const choose = (next: "week" | "month") => {
    setPeriod(next);
    try {
      localStorage.setItem(KEY, next);
    } catch {
      // Storage blocked: the choice lasts for this visit only.
    }
  };
  return [period, choose] as const;
}
