import { formatWhole, type Paise } from "@trace/shared/money";
import { monthPace, type MonthPace } from "@trace/shared/month-pace";
import type { Overview } from "@trace/shared/overview";
import { shortDay } from "@trace/shared/dates";

export type PaceChip = { tone: "good" | "bad" | "quiet"; direction?: "up" | "down"; text: string };

export type SpentHero = {
  /** The month's spending so far, in paise. */
  spent: Paise;
  /** What the plan lets the month take (spent plus left to spend), in paise; null without a plan or with nothing to pace. */
  planTotal: Paise | null;
  /** Whether the person has a plan at all (decides the "Plan your month" invite). */
  hasPlan: boolean;
  pace: MonthPace | null;
  chip: PaceChip | null;
  /** "of ₹92,000" beside the figure; null without a plan total. */
  of: string | null;
  /** The chart's tooltip: "Today, 22 Dec · ₹61,400 spent". */
  tooltip: string;
  /** One sentence for screen readers; the drawing is hidden from them. */
  summary: string;
};

/** The chip beside the figure: "₹4,180 under plan" (green), "₹900 over plan" (red), "On plan". Null for a month with nothing to pace. */
export function paceChip(pace: MonthPace): PaceChip | null {
  if (pace.state === "none") return null;
  if (pace.state === "on") return { tone: "quiet", text: "On plan" };
  const amount = pace.rupees == null ? null : formatWhole(pace.rupees * 100);
  if (pace.state === "under") return { tone: "good", direction: "down", text: `${amount ? `${amount} ` : ""}${amount ? "under plan" : "Under plan"}` };
  return { tone: "bad", direction: "up", text: `${amount ? `${amount} ` : ""}${amount ? "over plan" : "Over plan"}` };
}

/**
 * The words and figures of Home's "Spent this month" hero. With a plan the month's total is spent plus left to spend (the
 * same total Android's Month pace uses) and the chip says how far under or over the even pace the month is today.
 */
export function spentHero(overview: Overview): SpentHero {
  const spent = overview.month.spent;
  const plan = overview.plan;
  const pace = plan ? monthPace(overview.today, spent, plan.leftToSpend) : null;
  const total = plan ? spent + plan.leftToSpend : 0;
  const planTotal = total > 0 ? total : null;
  const chip = pace ? paceChip(pace) : null;
  const when = `Today, ${shortDay(overview.today, overview.today, { year: false })}`;
  const tooltip = `${when} · ${formatWhole(spent)} spent`;
  const of = planTotal ? `of ${formatWhole(planTotal)}` : null;
  const summary = `Spent this month ${formatWhole(spent)}${of ? ` ${of}` : ""}.${chip ? ` ${chip.text}.` : ""}${plan ? "" : " No plan yet: Plan your month shows what you can spend each day."}`;
  return { spent, planTotal, hasPlan: Boolean(plan), pace, chip, of, tooltip, summary };
}
