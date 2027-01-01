import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { settingsQuery } from "@/lib/settings";
import { trendsQuery } from "@/lib/trends";
import { firstStepsState } from "../utils/first-steps";

const key = (userId: string) => `trace.home.steps-hidden.${userId}`;

function readHidden(userId: string): boolean {
  try {
    return localStorage.getItem(key(userId)) === "1";
  } catch {
    // Storage can be blocked (private mode): the steps then show again next visit, which is harmless.
    return false;
  }
}

/** Still on its way: nothing yet, no failed attempt, and not paused offline. */
const coming = (q: { data: unknown; isError: boolean; failureCount: number; fetchStatus: string }) => q.data === undefined && !q.isError && q.failureCount === 0 && q.fetchStatus !== "paused";

/**
 * The facts behind Home's first steps, and "Hide these steps" (remembered on this device per person). `hasAccount` is
 * undefined until the accounts load; `accountsComing` says they are still expected.
 */
export function useFirstSteps({ userId, hasAccount, accountsComing, today }: { userId: string; hasAccount: boolean | undefined; accountsComing: boolean; today: string }) {
  const settings = useQuery(settingsQuery);
  // The same request as Total spent, which also carries the date of the first payment.
  const trends = useQuery(trendsQuery(6));
  const [hidden, setHidden] = useState(() => readHidden(userId));
  const income = settings.data?.monthlyIncome;
  const firstDate = trends.data?.firstDate;
  const loading = (hasAccount === undefined && accountsComing) || coming(settings) || coming(trends);
  return {
    state: firstStepsState({ hidden, hasAccount, income, firstDate, today, loading }),
    firstDate,
    hasPay: typeof income === "number",
    hide: () => {
      try {
        localStorage.setItem(key(userId), "1");
      } catch {
        // See readHidden: the steps hide for this visit anyway.
      }
      setHidden(true);
    },
  };
}
