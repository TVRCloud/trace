import { daysBetween } from "@trace/shared/dates";

/** How long after the first payment Home still asks for the monthly pay. */
const PAY_NUDGE_DAYS = 30;

/** Nothing; not known yet; the steps in place of the panels (no payment yet); or the steps above the panels. */
export type FirstStepsState = "none" | "pending" | "start" | "above";

export type FirstStepsFacts = {
  /** "Hide these steps" was pressed on this device. */
  hidden: boolean;
  /** Each fact is undefined until it has loaded. */
  hasAccount: boolean | undefined;
  /** Monthly pay in paise; null when never set. */
  income: number | null | undefined;
  /** The date of the first payment; null when there is none. */
  firstDate: string | null | undefined;
  today: string;
  /** A missing fact is still on its way (false once a request failed or is paused offline). */
  loading: boolean;
};

/**
 * Whether Home shows the first steps: while there is no live account or no payment, or while only the pay is missing and
 * the first payment is at most 30 days old. An established person is ruled out as early as the loaded facts allow, and a
 * fact that could not load claims nothing.
 */
export function firstStepsState({ hidden, hasAccount, income, firstDate, today, loading }: FirstStepsFacts): FirstStepsState {
  if (hidden) return "none";
  if (hasAccount && firstDate && (typeof income === "number" || daysBetween(firstDate, today) - 1 > PAY_NUDGE_DAYS)) return "none";
  if (hasAccount === undefined || income === undefined || firstDate === undefined) return loading ? "pending" : "none";
  return firstDate === null ? "start" : "above";
}
