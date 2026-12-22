import { formatWhole } from "./money";
import { daysInMonth } from "./dates";

export type PaceState = "none" | "under" | "over" | "on";

export type MonthPace = {
  /** How much of the month's spendable total is spent, 0 to 100. */
  spentPct: number;
  /** How far through the month today ends, 0 to 100. */
  todayPct: number;
  /**
   * Spent less than the even pace by the end of today ("under"), more ("over"), within a rupee ("on"), or the month has
   * nothing at all ("none": nothing spent and nothing left).
   */
  state: PaceState;
  /** Whole rupees under or over the pace (never negative); null when there is no total to take a pace from. */
  rupees: number | null;
  day: number;
  days: number;
};

/**
 * Where the month's track sits: spent against what the month can take (spent + left to spend; all of it when over),
 * and the pace tick at the end of today. The tick follows calendar days of the month `today` is in; the month start
 * day (wave 3b) swaps only this function's day maths. The Android app has the same rule
 * (`month-pace-golden.json` pins both).
 */
export function monthPace(today: string, monthSpent: number, leftToSpend: number): MonthPace {
  const day = Number(today.slice(8));
  const days = daysInMonth(today);
  const total = monthSpent + leftToSpend;
  const todayPct = (day / days) * 100;
  if (total <= 0) {
    // Nothing spent and nothing left: no words, an empty track. Spending with no total is over, the track full.
    if (monthSpent <= 0) return { spentPct: 0, todayPct, state: "none", rupees: null, day, days };
    return { spentPct: 100, todayPct, state: "over", rupees: null, day, days };
  }
  const spentPct = leftToSpend <= 0 ? 100 : Math.min(100, Math.max(0, (monthSpent / total) * 100));
  const diff = Math.round((total * day) / days) - monthSpent;
  const rupees = Math.floor((Math.abs(diff) + 50) / 100);
  const state: PaceState = rupees === 0 ? "on" : diff > 0 ? "under" : "over";
  return { spentPct, todayPct, state, rupees, day, days };
}

/** The pace in plain words: "₹627 under pace", "₹300 over pace", "on pace"; null when the month has nothing to pace. */
export function paceWords(pace: MonthPace, format: (p: number) => string = formatWhole): string | null {
  if (pace.state === "none") return null;
  if (pace.state === "on") return "on pace";
  const dir = `${pace.state} pace`;
  return pace.rupees == null ? dir : `${format(pace.rupees * 100)} ${dir}`;
}
