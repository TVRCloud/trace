import type { MoneyPlan } from "@trace/shared/money-plan";

/** What Home's panels read from the month's plan query (the plan, its budgets and its bills still due). */
export type PlanRead = { data?: MoneyPlan; isPending: boolean; isError: boolean; isFetching: boolean; error?: unknown; refetch: () => unknown };
