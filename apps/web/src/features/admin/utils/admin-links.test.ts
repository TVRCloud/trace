import { describe, expect, it } from "vitest";
import { canSendMessages, visibleAdminLinks } from "./admin-links";

describe("admin tabs", () => {
  it("hides Messages without notifications.send", () => {
    const labels = visibleAdminLinks(["config.read", "users.read"]).map((l) => l.label);
    expect(labels).not.toContain("Messages");
    expect(labels).toContain("Users");
  });
  it("shows Messages with notifications.send", () => {
    expect(visibleAdminLinks(["notifications.send"]).map((l) => l.label)).toContain("Messages");
    expect(canSendMessages(["notifications.send"])).toBe(true);
    expect(canSendMessages([])).toBe(false);
  });
});
