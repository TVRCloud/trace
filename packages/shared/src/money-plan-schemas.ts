import { z } from "zod";

// The money plan's contract (ADR 0036): buckets, the needs / wants / savings split, and the shapes of
// GET /api/plan, Overview's `plan` and the weekly review's `split`. Shared by the API, web and Android;
// the arithmetic lives in money-plan.ts. All amounts are paise.

/** A spending category's bucket; null on a category means "not sorted". */
export const BUCKETS = ["need", "want", "savings"] as const;
export const bucketSchema = z.enum(BUCKETS, "Pick need, want or savings.");
export type Bucket = z.infer<typeof bucketSchema>;
export const BUCKET_LABELS: Record<Bucket, string> = { need: "Need", want: "Want", savings: "Savings" };

/** The split of take-home pay in whole percents; all three add up to 100. */
const percent = z.number().int("Use whole percents.").min(0, "Use 0 to 100.").max(100, "Use 0 to 100.");
export const splitSchema = z
  .object({ needs: percent, wants: percent, savings: percent })
  .refine((s) => s.needs + s.wants + s.savings === 100, { message: "The three parts must add up to 100%.", path: ["savings"] });
export type SplitPercent = z.infer<typeof splitSchema>;

/** The presets the setup offers, in order; custom is any split adding up to 100. Savings never below 10% here. */
export const SPLIT_PRESETS: readonly SplitPercent[] = [
  { needs: 50, wants: 30, savings: 20 },
  { needs: 60, wants: 20, savings: 20 },
  { needs: 70, wants: 20, savings: 10 },
];

/** Take-home pay a month in paise; null means "use the 3-month average". */
export const monthlyIncomeSchema = z
  .number({ message: "Enter your take-home pay, like 88000." })
  .int("Enter a whole amount.")
  .min(1, "Enter an amount above zero.")
  .max(1_000_000_000_000, "That is more than the app can count.")
  .nullable();

/** Account types that can count as savings (ADR 0036): every type but a credit card. */
export const SAVINGS_ACCOUNT_TYPES = ["bank", "cash", "wallet", "savings", "investment"] as const;
/** The 400 on `countsAsSavings` for a credit card. */
export const SAVINGS_TYPE_MESSAGE = "Only bank, savings, cash, wallet or investment accounts can count as savings.";

/** The default categories setup can add for people who lack them (ADR 0036). */
export const PLAN_DEFAULTS = ["investments", "emi"] as const;

/** PUT /api/categories/buckets: the setup sheet's category list in one write, plus optional new defaults. */
export const setBucketsSchema = z
  .object({
    items: z
      .array(z.object({ id: z.uuid("Pick one of your categories."), bucket: bucketSchema.nullable() }))
      .max(200, "Send at most 200 categories.")
      .refine((items) => new Set(items.map((i) => i.id)).size === items.length, "Each category once."),
    addDefaults: z.array(z.enum(PLAN_DEFAULTS)).max(PLAN_DEFAULTS.length).default([]),
  })
  .refine((v) => v.items.length > 0 || v.addDefaults.length > 0, "Send at least one change.");
export type SetBucketsInput = z.input<typeof setBucketsSchema>;

/** Where plan income came from: set by the person, the last 3 full months averaged, budgets only, or nothing yet. */
export const PLAN_BASES = ["set", "average", "budgets", "none"] as const;
export type PlanBasis = (typeof PLAN_BASES)[number];

/** Why a figure is rough: payments waiting in Review, income averaged, no income (budgets only or none), money not sorted, a first partial month. */
export const ROUGH_REASONS = ["waiting", "average", "noIncome", "unsorted", "partial"] as const;
export type RoughReason = (typeof ROUGH_REASONS)[number];

const paise = z.number().int();
const date = z.string();

export const confidenceSchema = z.object({
  level: z.enum(["good", "rough"]),
  reasons: z.array(z.enum(ROUGH_REASONS)),
  /** "Couldn't match" captures waiting in Review: not transactions yet, so not counted. */
  waitingCount: z.number().int(),
  waitingAmount: paise,
  unsorted: paise,
});

export const planBillSchema = z.object({
  seriesId: z.string(),
  payee: z.string().nullable(),
  amount: paise,
  date,
  categoryId: z.string().nullable(),
  bucket: bucketSchema.nullable(),
});

const bucketLine = z.object({ target: paise, spent: paise, inBudgets: paise, billsDue: paise });

/** Everything workOutPlan works out (GET /api/plan without the budgets). */
export const planCoreSchema = z.object({
  month: z.string(),
  /** today: the person's day (the period end for a past month, the start for a future one). daysLeft counts today. partialFrom: the first day counted in a first, partial month. */
  period: z.object({ start: date, end: date, today: date, daysLeft: z.number().int(), partialFrom: date.nullable() }),
  /** plan: what the plan is built on (null for budgets or none); cameIn: income received this month (shown, never substituted); average: last 3 full months, null under 3 months of history. */
  income: z.object({ plan: paise.nullable(), basis: z.enum(PLAN_BASES), cameIn: paise, average: paise.nullable() }),
  /** saved: transfers into savings accounts (net of money taken out) + savings-bucket spending. setAside: max(target, saved + scheduled), or saved + scheduled without a split. */
  savings: z.object({ target: paise.nullable(), saved: paise, scheduled: paise, setAside: paise }),
  /** Spending by bucket; savings is SIP-like spending (counted as saved, not spent). today: today's spent (needs, wants, not sorted). */
  spent: z.object({ needs: paise, wants: paise, savings: paise, unsorted: paise, today: paise }),
  bills: z.object({ total: paise, items: z.array(planBillSchema) }),
  keptForBudgets: z.object({ total: paise, items: z.array(z.object({ categoryId: z.string(), amount: paise })) }),
  /** Null when there is no plan income and no budget (basis none): show the invitation instead. */
  leftToSpend: paise.nullable(),
  /** "₹X more than planned": set (positive) when leftToSpend is below zero, else null. */
  overBy: paise.nullable(),
  /** Fixed for the day: (leftToSpend + spent today) / daysLeft. Null for a past or future month, or when over plan. */
  perDay: paise.nullable(),
  /** perDay − spent today; negative when today went past it. Null with perDay. */
  leftToday: paise.nullable(),
  /** Null when the split is off or there is no plan income. */
  split: z
    .object({
      percent: splitSchema,
      needs: bucketLine,
      /** paceSpent: where wants would be by today at an even pace; ahead: how far past it, only when more than 10% of the target. */
      wants: bucketLine.extend({ paceSpent: paise, ahead: paise.nullable() }),
      savings: z.object({ target: paise, saved: paise, reached: z.boolean() }),
    })
    .nullable(),
  /** Card dues, for information only: already counted when spent, never subtracted. */
  cards: z.array(z.object({ creditLineId: z.string(), name: z.string(), owed: paise, dueDate: date.nullable() })),
  confidence: confidenceSchema,
});
export type PlanCore = z.infer<typeof planCoreSchema>;

/** Overview's `plan`: null when no figure can be made (basis none). */
export const planSummarySchema = z.object({
  leftToSpend: paise,
  overBy: paise.nullable(),
  perDay: paise.nullable(),
  leftToday: paise.nullable(),
  daysLeft: z.number().int(),
  basis: z.enum(PLAN_BASES),
  confidence: confidenceSchema,
  /** With the split on: "Wants: ₹17,200 left of ₹26,400". */
  wants: z.object({ target: paise, spent: paise }).nullable(),
  /** A daily limit is set in Settings: it wins, so the card shows `limits.daily` and says so. */
  usesDailyLimit: z.boolean(),
});
export type PlanSummary = z.infer<typeof planSummarySchema>;

/** The weekly review's split line: "This week: ₹3,200 on needs, ₹1,900 on wants. Wants are at 22% of take-home this month (plan 30%)." */
export const weeklySplitSchema = z.object({
  needs: paise,
  wants: paise,
  /** Wants spent this month (the month the week ends in) as a whole percent of plan income. */
  wantsShare: z.number().int(),
  planWants: z.number().int(),
});
export type WeeklySplit = z.infer<typeof weeklySplitSchema>;

// What workOutPlan needs; the API reads it in one batch (plan.service.ts).

/** One group of this month's live transactions. Buckets are the category's, else its parent's. */
export type PlanRow = {
  type: "expense" | "income" | "transfer";
  bucket: Bucket | null;
  /**
   * Whether each side counts as savings, and whether the money went to a credit card (transfers). On an expense,
   * fromSavings marks one paid from a savings account: a savings-bucket one is not counted twice.
   */
  fromSavings: boolean;
  toSavings: boolean;
  toCard: boolean;
  date: string;
  amount: number;
};

/** A live, unpaused recurring series with a next date. */
export type PlanSeries = {
  id: string;
  type: "expense" | "income" | "transfer";
  amount: number;
  payee: string | null;
  categoryId: string | null;
  bucket: Bucket | null;
  fromSavings: boolean;
  toSavings: boolean;
  toCard: boolean;
  nextIndex: number;
  nextDue: string;
  every: number;
  unit: "day" | "week" | "month" | "year";
  startDate: string;
  endDate: string | null;
};

export type PlanBudget = { categoryId: string; bucket: Bucket | null; limit: number; spent: number; active: boolean };

export type PlanInput = {
  month: string;
  /** The person's today in their time zone. */
  today: string;
  monthlyIncome: number | null;
  split: SplitPercent | null;
  /** Income in each of the 3 full months before `month`, oldest first. */
  incomeByMonth: readonly number[];
  /** The person's first live transaction, null when none. */
  firstDate: string | null;
  rows: readonly PlanRow[];
  series: readonly PlanSeries[];
  budgets: readonly PlanBudget[];
  waiting: { count: number; amount: number };
  cards: PlanCore["cards"];
};
