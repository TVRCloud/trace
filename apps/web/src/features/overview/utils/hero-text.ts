import { formatMoney } from "@trace/shared/money";
import { type Overview, type Period, comparisonText } from "@trace/shared/overview";
import type { LeftTodayText } from "./left-today-text";
import type { MonthPace } from "./month-pace";

const money = (p: number) => formatMoney(p, { whole: true });

type WeekPeriod = Pick<Period, "spent" | "previousSpent">;

/** The plan hero's footer comparison: "₹260 less than last week". */
export function weekFooterText(week: WeekPeriod): string {
  if (week.spent === 0 && week.previousSpent === 0) return "Nothing spent yet";
  const diff = week.spent - week.previousSpent;
  if (diff === 0) return "Same as last week";
  return `${money(Math.abs(diff))} ${diff < 0 ? "less" : "more"} than last week`;
}

/** The no-plan hero's line under the figure: "₹260 less than by now last week". */
export function weekCompareText(week: WeekPeriod): string {
  return comparisonText(week, "week", money);
}

/** Which way the week moved, for the small arrow; null when flat or empty. */
export function weekDirection(week: WeekPeriod): "less" | "more" | null {
  if (week.spent === week.previousSpent) return null;
  return week.spent < week.previousSpent ? "less" : "more";
}

/** The pace in plain words: "₹627 under pace", "₹300 over pace", "on pace"; null when the month has nothing to pace. */
export function paceWords(pace: MonthPace): string | null {
  if (pace.state === "none") return null;
  if (pace.state === "on") return "on pace";
  const dir = `${pace.state} pace`;
  return pace.rupees == null ? dir : `${money(pace.rupees * 100)} ${dir}`;
}

/** One sentence for screen readers; the drawing (track, bars) is hidden, so this carries what it shows. */
export function planHeroSummary(text: LeftTodayText, pace: MonthPace, week: Overview["week"]): string {
  const first = text.today ? (text.over ? `${text.figure} over today's amount.` : `${text.figure} left to spend today${text.of ? `, ${text.of}` : ""}.`) : `${text.label}: ${text.figure}.`;
  const month = text.month ? ` ${text.month.amount} ${text.month.rest}.` : "";
  const days = text.daysToGo ? ` ${text.daysToGo}.` : "";
  const words = paceWords(pace);
  const track = ` Day ${pace.day} of ${pace.days}${words ? `: ${words}` : ""}.`;
  return `${first}${month}${days}${track} This week ${money(week.spent)}, ${weekFooterText(week).toLowerCase()}.`;
}

/** The no-plan summary: the week's spending and how it compares. */
export function weekHeroSummary(week: WeekPeriod, todayLine: string | null = null): string {
  return `Spent this week ${money(week.spent)}. ${weekCompareText(week)}. ${todayLine ? `${todayLine}. ` : ""}No plan yet: Plan your month shows what you can spend each day.`;
}
