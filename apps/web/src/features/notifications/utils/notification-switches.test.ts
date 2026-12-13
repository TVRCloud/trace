import { NOTIFICATION_KINDS } from "@trace/shared/notifications";
import { describe, expect, it } from "vitest";
import { NOTIFICATION_SWITCHES } from "./notification-switches";

describe("NOTIFICATION_SWITCHES", () => {
  it("has one switch for every kind, once", () => {
    expect(NOTIFICATION_SWITCHES.map((s) => s.kind).sort()).toEqual([...NOTIFICATION_KINDS].sort());
  });
});
