/// <reference types="node" />
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { D1Database, D1PreparedStatement, D1Result } from "@cloudflare/workers-types";
import { getPlatformProxy } from "wrangler";

// Test helpers for *.d1.test.ts only (never imported by the Worker): a real
// local D1 with every migration as shipped, and a wrapper that adds up D1's
// own `rows_read` and statement count, the numbers the free plan bills.

const DRIZZLE = join(import.meta.dirname, "../../drizzle");

/** Runs the migration files `keep` accepts (all by default), in order. A test that needs data from before a migration applies in two steps. */
export async function applyMigrations(DB: D1Database, keep: (file: string) => boolean = () => true): Promise<void> {
  for (const file of readdirSync(DRIZZLE).filter((f) => f.endsWith(".sql") && keep(f)).sort()) {
    for (const sql of readFileSync(join(DRIZZLE, file), "utf8").split("--> statement-breakpoint")) if (sql.trim()) await DB.prepare(sql).run();
  }
}

/** A fresh local D1 in a temp folder with all migrations applied, or none with `{ migrate: false }` (then use applyMigrations). */
export async function startD1(options: { migrate?: boolean } = {}): Promise<{ DB: D1Database; dispose: () => Promise<void> }> {
  const dir = mkdtempSync(join(tmpdir(), "trace-d1-"));
  const proxy = await getPlatformProxy<{ DB: D1Database }>({ configPath: join(DRIZZLE, "../wrangler.jsonc"), persist: { path: dir } });
  const DB = proxy.env.DB;
  if (options.migrate !== false) await applyMigrations(DB);
  return {
    DB,
    dispose: async () => {
      await proxy.dispose();
      rmSync(dir, { recursive: true, force: true });
    },
  };
}

/** rowsRead and rowsWritten: D1's rows_read and rows_written (triggers and index entries included); statements: every SQL statement; queries: D1 calls (a batch is one, as D1's per-invocation limit counts). */
export type Meter = { DB: D1Database; rowsRead: number; rowsWritten: number; statements: number; queries: number; reset: () => void };

const READ = /^\s*(select|with)\b/i;

/**
 * Wraps a D1 binding and counts rows read and statements sent. `raw()` returns
 * no meta, so for a read the statement also runs once through `all()` to learn
 * its rows_read (reads only, so nothing is written twice).
 */
export function meter(db: D1Database): Meter {
  const m: Meter = {
    DB: undefined as unknown as D1Database,
    rowsRead: 0,
    rowsWritten: 0,
    statements: 0,
    queries: 0,
    reset() {
      m.rowsRead = 0;
      m.rowsWritten = 0;
      m.statements = 0;
      m.queries = 0;
    },
  };
  const add = <T>(r: D1Result<T>) => {
    m.rowsRead += r.meta.rows_read ?? 0;
    m.rowsWritten += r.meta.rows_written ?? 0;
    return r;
  };
  const real = new WeakMap<object, D1PreparedStatement>();
  const wrap = (sql: string, stmt: D1PreparedStatement): D1PreparedStatement => {
    const w = {
      bind: (...values: unknown[]) => wrap(sql, stmt.bind(...values)),
      all: async () => {
        m.statements++;
        m.queries++;
        return add(await stmt.all());
      },
      run: async () => {
        m.statements++;
        m.queries++;
        return add(await stmt.run());
      },
      first: async (col?: string) => {
        m.statements++;
        m.queries++;
        const r = add(await stmt.all<Record<string, unknown>>());
        const row = r.results[0] ?? null;
        return col && row ? row[col] : row;
      },
      raw: async (opts?: { columnNames?: boolean }) => {
        m.statements++;
        m.queries++;
        if (READ.test(sql)) add(await stmt.all());
        return stmt.raw(opts as { columnNames: true });
      },
    } as unknown as D1PreparedStatement;
    real.set(w, stmt);
    return w;
  };
  m.DB = new Proxy(db, {
    get(target, key) {
      if (key === "prepare") return (sql: string) => wrap(sql, target.prepare(sql));
      if (key === "batch") {
        return async (stmts: D1PreparedStatement[]) => {
          m.statements += stmts.length;
          m.queries++;
          const results = await target.batch(stmts.map((s) => real.get(s) ?? s));
          for (const r of results) add(r);
          return results;
        };
      }
      const value = Reflect.get(target, key) as unknown;
      return typeof value === "function" ? (value as (...a: unknown[]) => unknown).bind(target) : value;
    },
  });
  return m;
}

const WRITE = /^\s*(insert|update|delete)\b/i;

/**
 * Wraps a D1 binding so `race` runs once, just before the first write (a write statement or a batch) reaches the
 * database: another device's change landing between a service's read and its write.
 */
export function raceBeforeWrite(db: D1Database, race: () => Promise<unknown>): D1Database {
  let pending: Promise<unknown> | null = null;
  const once = () => (pending ??= race());
  const real = new WeakMap<object, { stmt: D1PreparedStatement; sql: string }>();
  const wrap = (sql: string, stmt: D1PreparedStatement): D1PreparedStatement => {
    const before = async () => {
      if (WRITE.test(sql)) await once();
    };
    const w = {
      bind: (...values: unknown[]) => wrap(sql, stmt.bind(...values)),
      all: async () => (await before(), stmt.all()),
      run: async () => (await before(), stmt.run()),
      first: async (col?: string) => (await before(), col ? stmt.first(col) : stmt.first()),
      raw: async (opts?: { columnNames?: boolean }) => (await before(), stmt.raw(opts as { columnNames: true })),
    } as unknown as D1PreparedStatement;
    real.set(w, { stmt, sql });
    return w;
  };
  return new Proxy(db, {
    get(target, key) {
      if (key === "prepare") return (sql: string) => wrap(sql, target.prepare(sql));
      if (key === "batch") {
        return async (stmts: D1PreparedStatement[]) => {
          if (stmts.some((s) => WRITE.test(real.get(s)?.sql ?? ""))) await once();
          return target.batch(stmts.map((s) => real.get(s)?.stmt ?? s));
        };
      }
      const value = Reflect.get(target, key) as unknown;
      return typeof value === "function" ? (value as (...a: unknown[]) => unknown).bind(target) : value;
    },
  });
}
