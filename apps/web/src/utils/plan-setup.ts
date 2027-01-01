import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { amountInputValue, parseAmount } from "@trace/shared/money";
import type { Settings, UpdateSettingsInput } from "@trace/shared/settings";
import type { Bucket, SetBucketsInput } from "@trace/shared/money-plan-schemas";
import { bucketChanges, bucketOf, savingsCandidates } from "@trace/shared/plan-buckets";
import { type CustomSplitText, SPLIT_PRESETS, type SplitChoice, parseCustomSplit, splitChoiceOf } from "@trace/shared/plan-split";
import { limitFromText } from "./spend-limits";

// The one-sheet setup ("Plan your month", research 3.4): what it edits, and
// the writes it turns into. Only what changed is sent.

export type PlanDefault = "investments" | "emi";

export type SetupValues = {
  /** Take-home pay as typed, in rupees; empty uses the 3-month average. */
  income: string;
  choice: SplitChoice;
  custom: CustomSplitText;
  /** Expense category id → bucket. */
  buckets: Map<string, Bucket | null>;
  /** Savings candidate account id → counts as savings. */
  savings: Map<string, boolean>;
  addDefaults: PlanDefault[];
  /** "My own daily amount" as typed, in rupees (the old daily limit); empty means none. */
  daily: string;
  /** The weekly limit as typed; shown on the Weekly recap. Empty means none. */
  weekly: string;
};

export type SetupErrors = { income?: string; split?: string; daily?: string; weekly?: string };

const LIMIT_MESSAGE = "Enter an amount above zero, or leave it empty for none.";

/** Rupees with Indian grouping ("88,000"), for the field once it loses focus; text that isn't an amount stays as typed. */
export function groupedRupees(text: string): string {
  const paise = parseAmount(text);
  if (paise === null || paise <= 0) return text;
  return new Intl.NumberFormat("en-IN", { maximumFractionDigits: 2 }).format(paise / 100);
}

/** The setup's starting values from what is saved. */
export function setupFrom(settings: Pick<Settings, "monthlyIncome" | "split" | "dailyLimit" | "weeklyLimit">, categories: readonly Category[], accounts: readonly Account[]): SetupValues {
  const split = settings.split;
  // A first setup starts on the classic split; "Don't split" is one tap away.
  const choice = settings.monthlyIncome === null && split === null ? "50/30/20" : splitChoiceOf(split);
  return {
    income: settings.monthlyIncome === null ? "" : groupedRupees(amountInputValue(settings.monthlyIncome)),
    choice,
    custom: split ? { needs: String(split.needs), wants: String(split.wants), savings: String(split.savings) } : { needs: "50", wants: "30", savings: "20" },
    buckets: new Map(categories.filter((c) => c.kind === "expense" && c.archivedAt === null).map((c) => [c.id, bucketOf(c)])),
    savings: new Map(savingsCandidates(accounts).map((a) => [a.id, a.countsAsSavings === true])),
    addDefaults: [],
    daily: settings.dailyLimit === null ? "" : amountInputValue(settings.dailyLimit),
    weekly: settings.weeklyLimit === null ? "" : amountInputValue(settings.weeklyLimit),
  };
}

export type SetupWrites = {
  settings: UpdateSettingsInput | null;
  buckets: SetBucketsInput | null;
  accounts: { id: string; countsAsSavings: boolean; base: number }[];
};

/** The split the chips and custom fields stand for, or the reason it can't be saved. */
export function chosenSplit(values: Pick<SetupValues, "choice" | "custom">): { ok: true; split: Settings["split"] } | { ok: false; error: string } {
  if (values.choice === "off") return { ok: true, split: null };
  if (values.choice === "custom") return parseCustomSplit(values.custom);
  const preset = SPLIT_PRESETS.find((p) => p.id === values.choice);
  return preset ? { ok: true, split: { needs: preset.needs, wants: preset.wants, savings: preset.savings } } : { ok: false, error: "Pick a split." };
}

/** The first setup's one plain line: the split that is saved if the details are left alone. Null while it can't be saved. */
export function startSplitLine(values: Pick<SetupValues, "choice" | "custom">): string | null {
  const chosen = chosenSplit(values);
  if (!chosen.ok) return null;
  if (!chosen.split) return "Trace won't split your pay. You can change it any time.";
  const { needs, wants, savings } = chosen.split;
  return `Trace starts with ${needs === 50 ? "half" : `${needs}%`} for needs, ${wants}% for wants and ${savings}% for savings. You can change it any time.`;
}

/** The writes for the setup, or the field errors to show. */
export function setupWrites(
  values: SetupValues,
  saved: { settings: Pick<Settings, "monthlyIncome" | "split" | "dailyLimit" | "weeklyLimit">; categories: readonly Category[]; accounts: readonly Account[] },
): { ok: true; writes: SetupWrites } | { ok: false; errors: SetupErrors } {
  const errors: SetupErrors = {};
  const text = values.income.trim();
  const income = text === "" ? null : parseAmount(text);
  if (text !== "" && (income === null || income <= 0)) errors.income = "Enter your take-home pay, like 88000.";
  const split = chosenSplit(values);
  if (!split.ok) errors.split = split.error;
  const daily = limitFromText(values.daily);
  const weekly = limitFromText(values.weekly);
  if (daily === undefined) errors.daily = LIMIT_MESSAGE;
  if (weekly === undefined) errors.weekly = LIMIT_MESSAGE;
  if (errors.income || errors.split || errors.daily || errors.weekly || !split.ok || daily === undefined || weekly === undefined) return { ok: false, errors };

  const settings: UpdateSettingsInput = {};
  if (income !== saved.settings.monthlyIncome) settings.monthlyIncome = income;
  if (JSON.stringify(split.split) !== JSON.stringify(saved.settings.split)) settings.split = split.split;

  if (daily !== saved.settings.dailyLimit) settings.dailyLimit = daily;
  if (weekly !== saved.settings.weeklyLimit) settings.weeklyLimit = weekly;

  const before = new Map(saved.categories.filter((c) => c.kind === "expense").map((c) => [c.id, bucketOf(c)]));
  const items = bucketChanges(before, values.buckets);
  const buckets = items.length || values.addDefaults.length ? { items, addDefaults: values.addDefaults } : null;

  const accounts = saved.accounts
    .filter((a) => values.savings.has(a.id) && values.savings.get(a.id) !== (a.countsAsSavings === true))
    .map((a) => ({ id: a.id, countsAsSavings: values.savings.get(a.id) === true, base: a.updatedAt }));

  return { ok: true, writes: { settings: Object.keys(settings).length ? settings : null, buckets, accounts } };
}
