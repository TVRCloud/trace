import { z } from "@hono/zod-openapi";
import { appConfig } from "@trace/db";
import { APP_CONTROLS, type AppConfig, type AppControlKey, parseAppConfig } from "@trace/shared";
import type { D1Database } from "@cloudflare/workers-types";
import { createDb } from "./db";

/** The app controls as an OpenAPI schema (ADR 0020). */
export const ConfigSchema = z
  .object({
    auth_look: z.enum(APP_CONTROLS.auth_look.schema.options),
    screenshots_allowed: z.boolean(),
  })
  .openapi("AppConfig");

export type ControlMeta = { updatedAt: number; updatedBy: string | null };

/** All stored rows: values as a full config (defaults filled) plus when and by whom each was changed. */
export async function readAppConfig(d1: D1Database): Promise<{ config: AppConfig; meta: Partial<Record<AppControlKey, ControlMeta>> }> {
  const rows = await createDb(d1).select().from(appConfig).all();
  const raw: Record<string, unknown> = {};
  const meta: Record<string, ControlMeta> = {};
  for (const row of rows) {
    try {
      raw[row.key] = JSON.parse(row.value);
    } catch {
      // A corrupt row falls back to the default.
    }
    meta[row.key] = { updatedAt: row.updatedAt, updatedBy: row.updatedBy };
  }
  return { config: parseAppConfig(raw), meta };
}

/** Stores one already-validated value. */
export async function writeAppControl(d1: D1Database, key: AppControlKey, value: unknown, userId: string | undefined) {
  const updatedAt = Date.now();
  const row = { key, value: JSON.stringify(value), updatedAt, updatedBy: userId ?? null };
  await createDb(d1)
    .insert(appConfig)
    .values(row)
    .onConflictDoUpdate({ target: appConfig.key, set: { value: row.value, updatedAt, updatedBy: row.updatedBy } });
  return { updatedAt };
}
