import type { D1Database } from "@cloudflare/workers-types";
import { accounts, transactions, userSettings } from "@trace/db";
import type { Currency, Settings, UpdateSettingsInput } from "@trace/shared/settings";
import { eq, sql } from "drizzle-orm";
import { createDb } from "../../lib/db";
import { ensureUserSetup } from "../../lib/user-setup";

/** Your settings; made with defaults the first time. */
export async function getSettings(d1: D1Database, userId: string): Promise<Settings> {
  await ensureUserSetup(d1, userId);
  const db = createDb(d1);
  const [row, money] = await Promise.all([
    db.select().from(userSettings).where(eq(userSettings.userId, userId)),
    // Any money in the app locks the currency: an account with a balance, or any transaction.
    db.all<{ n: number }>(sql`
      select (select count(*) from ${accounts} where ${accounts.userId} = ${userId} and ${accounts.deletedAt} is null and ${accounts.openingBalance} <> 0)
           + (select count(*) from ${transactions} where ${transactions.userId} = ${userId} and ${transactions.deletedAt} is null) as n`),
  ]);
  const s = row[0]!;
  return {
    baseCurrency: s.baseCurrency as Currency,
    timezone: s.timezone,
    weekStartsOn: s.weekStartsOn,
    dailyLimit: s.dailyLimit,
    weeklyLimit: s.weeklyLimit,
    currencyLocked: (money[0]?.n ?? 0) > 0,
  };
}

export type SettingsError = "CURRENCY_LOCKED";

export async function updateSettings(
  d1: D1Database,
  userId: string,
  input: UpdateSettingsInput,
): Promise<{ ok: true; value: Settings } | { ok: false; error: SettingsError }> {
  const current = await getSettings(d1, userId);
  if (input.baseCurrency && input.baseCurrency !== current.baseCurrency && current.currencyLocked) {
    return { ok: false, error: "CURRENCY_LOCKED" };
  }
  await createDb(d1)
    .update(userSettings)
    .set({ ...input, updatedAt: Date.now() })
    .where(eq(userSettings.userId, userId));
  return { ok: true, value: { ...current, ...input } as Settings };
}

