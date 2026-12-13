import { NOTIFICATION_LINKS } from "@trace/shared/notifications";
import { describe, expect, it } from "vitest";
import { notificationTarget } from "./notification-target";

describe("notificationTarget", () => {
  it("opens every link the server makes", () => {
    for (const link of Object.values(NOTIFICATION_LINKS)) expect(notificationTarget(link)).toBe(link);
  });
  it("opens Home for a link this app does not have", () => {
    expect(notificationTarget("/budgets/123")).toBe("/overview");
    expect(notificationTarget("")).toBe("/overview");
  });
});
