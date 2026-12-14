import { describe, expect, it } from "vitest";
import type { Account } from "@trace/shared/accounts";
import { statusOf } from "./card-status";

const card = (balance: number, dueDay: number | null) => ({ balance, card: { dueDay } as NonNullable<Account["card"]> });
const same = (t: string) => t;

describe("statusOf", () => {
  it("says nothing is owed for a settled card", () => {
    expect(statusOf(card(0, 5), "2026-12-14", same)).toEqual({ text: "Nothing owed", tone: "text-ink2" });
  });
  it("says in credit when the card is paid ahead", () => {
    expect(statusOf(card(50_000, 5), "2026-12-14", same).text).toBe("In credit");
  });
  it("gives what is owed and when it is due", () => {
    const s = statusOf(card(-123_400, 20), "2026-12-14", same);
    expect(s.text).toMatch(/owed · Due in 6 days$/);
    expect(s.tone).toBe("text-ink");
  });
  it("gives only what is owed when no due day is set", () => {
    expect(statusOf(card(-123_400, null), "2026-12-14", same).text).toMatch(/owed$/);
    expect(statusOf(card(-123_400, null), "2026-12-14", same).text).not.toMatch(/Due/);
  });
  it("hides the amount through mask but keeps the due date", () => {
    const s = statusOf(card(-123_400, 15), "2026-12-14", (t) => t.replace(/₹[\d,]+/, "₹ ••••"));
    expect(s.text).toBe("₹ •••• owed · Due tomorrow");
  });
});
