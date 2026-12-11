import type { Paise } from "@trace/shared/money";
import type { SplitPercent } from "@trace/shared/money-plan-schemas";

// The needs / wants / savings split (ADR 0036): presets, custom percents and
// the preview of what each part comes to.

export const SPLIT_PRESETS = [
  { id: "50/30/20", needs: 50, wants: 30, savings: 20 },
  { id: "60/20/20", needs: 60, wants: 20, savings: 20 },
  { id: "70/20/10", needs: 70, wants: 20, savings: 10 },
] as const;

/** What the setup's chips show as picked: a preset, custom percents, or no split. */
export type SplitChoice = (typeof SPLIT_PRESETS)[number]["id"] | "custom" | "off";

/** "50/30/20". */
export function splitLabel(split: SplitPercent): string {
  return `${split.needs}/${split.wants}/${split.savings}`;
}

/** The chip a saved split matches: its preset, else custom; null is no split. */
export function splitChoiceOf(split: SplitPercent | null): SplitChoice {
  if (!split) return "off";
  return SPLIT_PRESETS.find((p) => p.id === splitLabel(split))?.id ?? "custom";
}

export type CustomSplitText = { needs: string; wants: string; savings: string };
export type CustomSplitResult = { ok: true; split: SplitPercent } | { ok: false; error: string };

/** Three typed percents: whole numbers from 0 to 100 that add up to 100. */
export function parseCustomSplit(text: CustomSplitText): CustomSplitResult {
  const parts = [text.needs, text.wants, text.savings].map((t) => t.trim());
  if (parts.some((t) => t === "")) return { ok: false, error: "Enter a percent for needs, wants and savings." };
  if (parts.some((t) => !/^\d{1,3}$/.test(t))) return { ok: false, error: "Use whole percents, like 50." };
  const [needs, wants, savings] = parts.map(Number) as [number, number, number];
  if ([needs, wants, savings].some((n) => n > 100)) return { ok: false, error: "Each part can be at most 100%." };
  const total = needs + wants + savings;
  if (total !== 100) return { ok: false, error: `These add up to ${total}%. Make them add up to 100%.` };
  return { ok: true, split: { needs, wants, savings } };
}

/** What each part of the split comes to on a take-home figure; savings takes the rounding so the parts add up. */
export function splitAmounts(income: Paise, split: SplitPercent): { needs: Paise; wants: Paise; savings: Paise } {
  const needs = Math.round((income * split.needs) / 100);
  const wants = Math.round((income * split.wants) / 100);
  return { needs, wants, savings: income - needs - wants };
}

/** A bar's fill as a whole percent of its target (0 to 100); a target of 0 fills nothing. */
export function barPercent(value: Paise, target: Paise): number {
  if (target <= 0) return 0;
  return Math.max(0, Math.min(100, Math.round((value / target) * 100)));
}
