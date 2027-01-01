import { describe, expect, it } from "vitest";
import { ADMIN_GROUP, MORE_GROUP, NAV_GROUPS, type NavItem, TAB_ITEMS, isNavActive, navGroups, showAdmin, sidebarGroups, tabIndexFor } from "./nav-items";

const all = (isAdmin: boolean, permissions?: readonly string[]) => navGroups(isAdmin, permissions).flatMap((g) => g.items);

describe("navGroups", () => {
  it("puts only Menu and Account in the sidebar, for admins too", () => {
    expect(sidebarGroups().map((g) => g.label)).toEqual(["Menu", "Account"]);
  });

  it("lists Menu, Account and More to everyone in the palette, and no Admin group to a non-admin", () => {
    expect(navGroups(false).map((g) => g.label)).toEqual(["Menu", "Account", "More"]);
  });

  it("lists the Menu pages in order, with the review count on Transactions, and Settings alone under Account", () => {
    expect(NAV_GROUPS[0]?.items.map((i) => i.label)).toEqual(["Home", "Transactions", "Plan", "Bills", "Accounts", "Cards", "Trends"]);
    expect(NAV_GROUPS[0]?.items.find((i) => i.badge === "review")?.label).toBe("Transactions");
    expect(NAV_GROUPS[1]?.items.map((i) => i.label)).toEqual(["Settings"]);
  });

  it("keeps Review, Weekly recap, Notifications and Budgets for the palette", () => {
    expect(MORE_GROUP.items.map((i) => i.label)).toEqual(["Review", "Weekly recap", "Notifications", "Budgets"]);
  });

  it("adds the Admin group last for an admin, with every admin page while permissions load", () => {
    const groups = navGroups(true);
    expect(groups.map((g) => g.label)).toEqual(["Menu", "Account", "More", "Admin"]);
    expect(groups[3]?.items.map((i) => i.label)).toEqual(["Dashboard", "Users", "Messages", "Activity", "App controls", "Unmatched"]);
  });

  it("hides Messages from an admin who may not send messages", () => {
    expect(all(true, []).map((i) => i.label)).not.toContain("Messages");
    expect(all(true, ["notifications.send"]).map((i) => i.label)).toContain("Messages");
  });

  it("never lists a path twice, and keeps the four phone tabs in the sidebar", () => {
    const paths = all(true).map((i) => i.to + (i.hash ?? ""));
    expect(new Set(paths).size).toBe(paths.length);
    for (const tab of TAB_ITEMS) expect(paths).toContain(tab.to);
    expect(TAB_ITEMS.map((t) => t.label)).toEqual(["Home", "Transactions", "Plan", "Accounts"]);
  });

  it("points Budgets at the budgets list on Plan", () => {
    const budgets = MORE_GROUP.items.find((i) => i.label === "Budgets");
    expect([budgets?.to, budgets?.hash]).toEqual(["/plan", "plan-budgets"]);
  });

  it("points Bills at /recurring", () => {
    expect(NAV_GROUPS[0]?.items.find((i) => i.label === "Bills")?.to).toBe("/recurring");
  });
});

describe("isNavActive", () => {
  const items: readonly NavItem[] = [...NAV_GROUPS.flatMap((g) => g.items), ...MORE_GROUP.items, ...ADMIN_GROUP.items];
  const active = (path: string) => items.filter((i) => isNavActive(path, i, items)).map((i) => i.label);

  it("marks the page itself", () => {
    expect(active("/overview")).toEqual(["Home"]);
    expect(active("/review")).toEqual(["Review"]);
  });

  it("gives a child path to the longest item", () => {
    expect(active("/plan/trends")).toEqual(["Trends"]);
    expect(active("/plan")).toEqual(["Plan"]);
    expect(active("/plan/budgets")).toEqual(["Plan"]);
    expect(active("/accounts/cards")).toEqual(["Cards"]);
    expect(active("/accounts/some-id")).toEqual(["Accounts"]);
    expect(active("/admin/users")).toEqual(["Users"]);
    expect(active("/admin")).toEqual(["Dashboard"]);
  });

  it("marks Settings, Bills and Notifications, and nothing on a page no item points at", () => {
    expect(active("/settings")).toEqual(["Settings"]);
    expect(active("/recurring")).toEqual(["Bills"]);
    expect(active("/notifications")).toEqual(["Notifications"]);
    expect(active("/categories")).toEqual([]);
  });
});

describe("tabIndexFor", () => {
  it("maps pages to the phone tabs", () => {
    expect(tabIndexFor("/overview")).toBe(0);
    expect(tabIndexFor("/transactions")).toBe(1);
    expect(tabIndexFor("/review")).toBe(1);
    expect(tabIndexFor("/plan/trends")).toBe(2);
    expect(tabIndexFor("/recurring")).toBe(2);
    expect(tabIndexFor("/weekly-review")).toBe(2);
    expect(tabIndexFor("/accounts/cards")).toBe(3);
    expect(tabIndexFor("/settings")).toBe(-1);
  });
});

describe("showAdmin", () => {
  it("shows for an admin session, and for a stale session when /api/admin/me answers", () => {
    expect(showAdmin(true, undefined)).toBe(true);
    expect(showAdmin(false, { permissions: [] })).toBe(true);
  });
  it("hides when the session is not admin and /api/admin/me refused (null) or has not answered", () => {
    expect(showAdmin(false, null)).toBe(false);
    expect(showAdmin(false, undefined)).toBe(false);
  });
});
