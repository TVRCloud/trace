import Storage from "expo-sqlite/kv-store";
import { useState } from "react";

const KEY = "trace.overviewPeriod";

/** Week or Month on the hero, remembered on this phone (old pref.overviewMonth); Week by default. */
export function usePeriodChoice() {
  const [period, setPeriod] = useState<"week" | "month">(() => (Storage.getItemSync(KEY) === "month" ? "month" : "week"));
  const choose = (next: "week" | "month") => {
    setPeriod(next);
    Storage.setItemSync(KEY, next);
  };
  return [period, choose] as const;
}
