import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { planQuery } from "@/lib/money-plan";
import { monthEndToAsk } from "@trace/shared/month-end";

const KEY = "trace.plan.month-end-dismissed";

function readDismissed(): string | null {
  try {
    return localStorage.getItem(KEY);
  } catch {
    // Storage can be blocked (private mode): the card then shows until the week ends, which is harmless.
    return null;
  }
}

/**
 * The month-end card's facts: in the first week of a month, last month's plan (one extra read, only then), and
 * "Not now", remembered on this device for that month. `left` is null when there is nothing to ask about.
 */
export function useMonthEnd(today: string, enabled: boolean) {
  const [dismissed, setDismissed] = useState(readDismissed);
  const month = enabled ? monthEndToAsk(today, dismissed) : null;
  const last = useQuery({ ...planQuery(month ?? ""), enabled: month !== null, staleTime: 60 * 60_000 });
  const left = month && last.data?.leftToSpend && last.data.leftToSpend > 0 ? last.data.leftToSpend : null;
  return {
    month,
    left,
    dismiss: () => {
      if (!month) return;
      try {
        localStorage.setItem(KEY, month);
      } catch {
        // See readDismissed: the card hides for this visit anyway.
      }
      setDismissed(month);
    },
  };
}
