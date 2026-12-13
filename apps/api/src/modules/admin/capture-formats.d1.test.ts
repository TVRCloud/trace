import type { D1Database } from "@cloudflare/workers-types";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { csvCell, listCaptureFormats, toCsv } from "./capture-formats.service";
import { startD1 } from "../../test/d1-harness";

// The admin outline list against a real local D1: the migrations as shipped.


let dispose: () => Promise<void>;
let DB: D1Database;

beforeAll(async () => {
  ({ DB, dispose } = await startD1());
  const insert = DB.prepare(
    "insert into capture_formats (id, sender, channel, parser_id, parser_version, reason, format, count, first_seen_at, last_seen_at) values (?, ?, 'sms', 'generic', 8, ?, ?, ?, 1000, ?)",
  );
  await DB.batch([
    insert.bind("a", "VM-SBIUPI", "not_money", "UPI-Mandate successfully {w} towards {w} for {amt} -SBI", 5, 3000),
    insert.bind("b", "AD-HDFCBK", "low_confidence", "Rs {amt} spent {w}", 5, 4000),
    insert.bind("c", "VM-SBIUPI", "low_confidence", "=SUM(A1) odd", 9, 2000),
    insert.bind("d", "JD-ICICIT", "not_money", "Autopay {w}", 1, 5000),
  ]);
}, 60_000);

afterAll(async () => {
  await dispose?.();
});

describe("listCaptureFormats", () => {
  it("orders by count, then last seen", async () => {
    const rows = await listCaptureFormats(DB, { limit: 200 });
    expect(rows.map((r) => r.id)).toEqual(["c", "b", "a", "d"]);
    expect(rows[0]).toMatchObject({ reason: "low_confidence", sender: "VM-SBIUPI", channel: "sms", parserId: "generic", parserVersion: 8, count: 9, firstSeenAt: 1000, lastSeenAt: 2000 });
  });

  it("filters by reason and by sender text in any case, and limits", async () => {
    expect((await listCaptureFormats(DB, { reason: "not_money", limit: 200 })).map((r) => r.id)).toEqual(["a", "d"]);
    expect((await listCaptureFormats(DB, { sender: "sbiupi", limit: 200 })).map((r) => r.id)).toEqual(["c", "a"]);
    expect((await listCaptureFormats(DB, { sender: "%", limit: 200 }))).toEqual([]);
    expect(await listCaptureFormats(DB, { limit: 2 })).toHaveLength(2);
  });
});

describe("csv", () => {
  it("quotes every field and neutralises formulas", async () => {
    expect(csvCell('say "hi"')).toBe('"say ""hi"""');
    for (const bad of ["=1+1", "+1", "-1", "@x"]) expect(csvCell(bad)).toBe(`"'${bad}"`);
    const csv = toCsv(await listCaptureFormats(DB, { limit: 200 }));
    const lines = csv.trimEnd().split("\r\n");
    expect(lines[0]).toBe('"id","reason","sender","channel","parserId","parserVersion","format","count","firstSeenAt","lastSeenAt"');
    expect(lines).toHaveLength(5);
    expect(lines[1]).toContain(`"'=SUM(A1) odd"`);
  });
});
