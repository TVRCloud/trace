import { NOTIFICATION_KINDS } from "@trace/shared/notifications";
import { Bell } from "lucide-react";
import { describe, expect, it } from "vitest";
import { notificationIcon } from "./notification-icon";

describe("notificationIcon", () => {
  it("has its own icon for every known kind", () => {
    for (const kind of NOTIFICATION_KINDS) expect(notificationIcon(kind)).not.toBe(Bell);
  });
  it("falls back to the bell for an unknown kind", () => {
    expect(notificationIcon("something_new")).toBe(Bell);
    expect(notificationIcon("toString")).toBe(Bell);
  });
});
