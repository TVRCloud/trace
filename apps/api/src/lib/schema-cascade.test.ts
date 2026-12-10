import * as schema from "@trace/db";
import { getTableColumns, is } from "drizzle-orm";
import { SQLiteTable, getTableConfig } from "drizzle-orm/sqlite-core";
import { describe, expect, it } from "vitest";

// Deleting an account is one `delete from user` (ADR 0031): every table that
// holds a person's data must cascade from the user row. This fails when a new
// table gets a user_id column without `ON DELETE CASCADE`, so it cannot leak.

const tables = (Object.values(schema) as unknown[]).filter((t): t is SQLiteTable => is(t, SQLiteTable));
const userTableName = getTableConfig(schema.user).name;

/** Columns that point at a person on purpose without owning data: kept, with the link cleared. */
const SET_NULL_ALLOWED = new Set(["admin_audit.actor_id", "app_config.updated_by"]);

describe("every table with a user link", () => {
  it("finds the tables (guards the test itself)", () => {
    expect(tables.length).toBeGreaterThan(10);
  });

  for (const table of tables) {
    const config = getTableConfig(table);
    const toUser = config.foreignKeys.filter((fk) => fk.reference().foreignTable === schema.user);

    it(`${config.name}: user_id is a cascading foreign key to ${userTableName}`, () => {
      const hasUserId = Object.values(getTableColumns(table)).some((c) => c.name === "user_id");
      if (!hasUserId) return;
      const fk = toUser.find((f) => f.reference().columns.some((c) => c.name === "user_id"));
      expect(fk, `${config.name}.user_id needs .references(() => user.id, { onDelete: "cascade" })`).toBeDefined();
      expect(fk?.onDelete).toBe("cascade");
    });

    it(`${config.name}: any other foreign key to ${userTableName} cascades or is an allowed set-null`, () => {
      for (const fk of toUser) {
        const column = fk.reference().columns[0]?.name ?? "";
        if (column === "user_id") continue;
        const ok = fk.onDelete === "cascade" || (fk.onDelete === "set null" && SET_NULL_ALLOWED.has(`${config.name}.${column}`));
        expect(ok, `${config.name}.${column} must cascade (or be added to SET_NULL_ALLOWED on purpose)`).toBe(true);
      }
    });
  }

  it("has no anonymous table that stores a user id under another name", () => {
    for (const table of tables) {
      const config = getTableConfig(table);
      const names = Object.values(getTableColumns(table)).map((c) => c.name);
      const strays = names.filter((n) => n !== "user_id" && /(^|_)user_id$/.test(n));
      expect(strays, `${config.name} has ${strays.join(", ")}: link it to user or rename`).toEqual([]);
    }
  });
});
