import { describe, expect, it } from "vitest";
import { type NotificationKind, notificationDetail } from "./notifications";
import golden from "./notifications-golden.json";

// The golden file is shared with the Android app: both must write the inbox's detail line the same way.

const format = (paise: number) => `P${paise}`;

describe("notifications-golden.json", () => {
  it("has enough cases", () => {
    expect(golden.cases.length).toBeGreaterThanOrEqual(10);
  });

  it.each(golden.cases.map((c, i) => ({ ...c, i })))("#$i $kind", ({ kind, data, expected }) => {
    expect(notificationDetail(kind as NotificationKind, data as Record<string, unknown> | null, format)).toEqual(expected);
  });
});
