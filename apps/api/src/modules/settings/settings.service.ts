import type { D1Database } from "@cloudflare/workers-types";
import { userSettings } from "@trace/db";
import type { SplitPercent } from "@trace/shared/money-plan-schemas";
import { type Currency, DEFAULT_SETTINGS, type Settings, type UpdateSettingsInput } from "@trace/shared/settings";
import { and, eq, getTableColumns, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { alreadyApplied } from "../../lib/saves";
import { ensureUserSetup } from "../../lib/user-setup";

// Settings (issue #17). Reads never write (performance rule 7): the row is
// made at sign-up, and only a person from before settings existed gets it made
// on a read, once.

/** Any money in the app locks the currency: an account with a balance, or any transaction. Two `exists`, a row or two read. */
const moneyExists = (userId: string) => sql<number>`(
  exists (select 1 from accounts where user_id = ${userId} and deleted_at is null and opening_balance <> 0)
  or exists (select 1 from transactions where user_id = ${userId} and deleted_at is null))`;

/** Your settings, and whether the currency is locked: one statement. Made with defaults the first time. */
export async function getSettings(d1: D1Database, userId: string): Promise<Settings> {
  const read = () =>
    createDb(d1)
      .select({ ...getTableColumns(userSettings), locked: moneyExists(userId) })
      .from(userSettings)
      .where(eq(userSettings.userId, userId))
      .get();
  let s = await read();
  if (!s) {
    await ensureUserSetup(d1, userId);
    s = await read();
  }
  if (!s) throw new Error("settings row missing after setup");
  return {
    baseCurrency: s.baseCurrency as Currency,
    timezone: s.timezone,
    weekStartsOn: s.weekStartsOn,
    dailyLimit: s.dailyLimit,
    weeklyLimit: s.weeklyLimit,
    monthlyIncome: s.monthlyIncome,
    split: splitOf(s),
    currencyLocked: Boolean(s.locked),
    updatedAt: s.updatedAt,
  };
}

/** The split from its three columns: all three set, else off (ADR 0036). */
export function splitOf(row: { splitNeeds: number | null; splitWants: number | null; splitSavings: number | null }): SplitPercent | null {
  const { splitNeeds: needs, splitWants: wants, splitSavings: savings } = row;
  return needs === null || wants === null || savings === null ? null : { needs, wants, savings };
}

export type DaySettings = Pick<Settings, "timezone" | "weekStartsOn" | "dailyLimit" | "weeklyLimit" | "monthlyIncome" | "split">;

/**
 * What screens need to work out "today" and the limits: time zone, week start
 * and limits and the split, from the primary key (one row read). Defaults when the row does
 * not exist yet, without writing it (a GET never writes).
 */
export async function getDaySettings(d1: D1Database, userId: string): Promise<DaySettings> {
  const row = await createDb(d1)
    .select({
      timezone: userSettings.timezone,
      weekStartsOn: userSettings.weekStartsOn,
      dailyLimit: userSettings.dailyLimit,
      weeklyLimit: userSettings.weeklyLimit,
      monthlyIncome: userSettings.monthlyIncome,
      splitNeeds: userSettings.splitNeeds,
      splitWants: userSettings.splitWants,
      splitSavings: userSettings.splitSavings,
    })
    .from(userSettings)
    .where(eq(userSettings.userId, userId))
    .get();
  if (row) {
    const { splitNeeds: _n, splitWants: _w, splitSavings: _s, ...rest } = row;
    return { ...rest, split: splitOf(row) };
  }
  return { timezone: DEFAULT_SETTINGS.timezone, weekStartsOn: DEFAULT_SETTINGS.weekStartsOn, dailyLimit: null, weeklyLimit: null, monthlyIncome: null, split: null };
}

export type SettingsError = "CURRENCY_LOCKED";

/**
 * Changes settings. With `base` (the updatedAt the edit was made from) the check is part of the UPDATE (ADR 0032):
 * a settings row changed since answers `CONFLICT` with the row as it is now, unless it already holds every value the
 * edit sends (a retry whose first try landed).
 */
export async function updateSettings(
  d1: D1Database,
  userId: string,
  input: UpdateSettingsInput,
  base?: number,
): Promise<{ ok: true; value: Settings } | { ok: false; error: SettingsError } | { ok: false; error: "CONFLICT"; current: Settings }> {
  const current = await getSettings(d1, userId);
  if (base !== undefined && current.updatedAt !== base && alreadyApplied(input, current)) return { ok: true, value: current };
  if (input.baseCurrency && input.baseCurrency !== current.baseCurrency && current.currencyLocked) {
    return { ok: false, error: "CURRENCY_LOCKED" };
  }
  const { split, ...rest } = input;
  const splitColumns =
    split === undefined ? {} : { splitNeeds: split?.needs ?? null, splitWants: split?.wants ?? null, splitSavings: split?.savings ?? null };
  const now = Math.max(Date.now(), current.updatedAt + 1);
  const updated = await createDb(d1)
    .update(userSettings)
    .set({ ...rest, ...splitColumns, updatedAt: now })
    .where(and(eq(userSettings.userId, userId), base === undefined ? undefined : eq(userSettings.updatedAt, base)))
    .returning({ userId: userSettings.userId });
  if (!updated.length) {
    // Changed between the read and the write (or since `base`): answer with the row as it is now.
    const latest = await getSettings(d1, userId);
    return alreadyApplied(input, latest) ? { ok: true, value: latest } : { ok: false, error: "CONFLICT", current: latest };
  }
  return { ok: true, value: { ...current, ...input, updatedAt: now } as Settings };
}
