import type { D1Database } from "@cloudflare/workers-types";
import * as schema from "@trace/db";
import { drizzle } from "drizzle-orm/d1";

export function createDb(d1: D1Database) {
  return drizzle(d1, { schema });
}
