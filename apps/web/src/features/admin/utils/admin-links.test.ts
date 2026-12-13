import { describe, expect, it } from "vitest";
import { ADMIN_LINKS, adminLinkFor, canSendMessages, visibleAdminLinks } from "./admin-links";

describe("admin menu", () => {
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
  it("lists the six pages in menu order", () => {
    expect(ADMIN_LINKS.map((l) => l.label)).toEqual(["Overview", "Users", "Messages", "Activity", "App controls", "Unmatched"]);
  });
  it("finds the page for a path", () => {
    expect(adminLinkFor("/admin").title).toBe("Overview");
    expect(adminLinkFor("/admin/").title).toBe("Overview");
    expect(adminLinkFor("/admin/users").title).toBe("Users");
    expect(adminLinkFor("/admin/unmatched").title).toBe("Unmatched messages");
    expect(adminLinkFor("/admin/nope").title).toBe("Overview");
  });
});
