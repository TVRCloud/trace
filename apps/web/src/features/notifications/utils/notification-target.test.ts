import { ANNOUNCEMENT_LINKS, NOTIFICATION_LINKS } from "@trace/shared/notifications";
import { describe, expect, it } from "vitest";
import { notificationDestination, notificationTarget } from "./notification-target";

describe("notificationTarget", () => {
  it("opens every link the server makes", () => {
    for (const link of Object.values(NOTIFICATION_LINKS)) expect(notificationTarget(link)).toBe(link);
  });
  it("opens every screen an announcement can name, Home for the root", () => {
    for (const { route } of ANNOUNCEMENT_LINKS) expect(notificationTarget(route)).toBe(route === "/" ? "/overview" : route);
  });
  it("opens Home for a link this app does not have", () => {
    expect(notificationTarget("/budgets/123")).toBe("/overview");
    expect(notificationTarget("")).toBe("/overview");
  });

  it("ignores a query on any link but the recap's week", () => {
    expect(notificationTarget("/weekly-review?week=2026-12-07")).toBe("/weekly-review");
    expect(notificationTarget("/plan?x=1")).toBe("/plan");
  });
});

describe("notificationDestination", () => {
  const recap = { kind: "weekly_recap", data: { from: "2026-12-07", to: "2026-12-13" } } as const;
  it("opens the recap at the week in the link", () => {
    expect(notificationDestination({ ...recap, link: "/weekly-review?week=2026-12-07" })).toEqual({ to: "/weekly-review", week: "2026-12-07" });
  });
  it("falls back to data.from for an old recap row", () => {
    expect(notificationDestination({ ...recap, link: "/weekly-review" })).toEqual({ to: "/weekly-review", week: "2026-12-07" });
  });
  it("drops a week that is not a real date, from the link or the data", () => {
    expect(notificationDestination({ ...recap, link: "/weekly-review?week=2026-02-30", data: { from: "nope" } })).toEqual({ to: "/weekly-review" });
    expect(notificationDestination({ kind: "weekly_recap", link: "/weekly-review", data: null })).toEqual({ to: "/weekly-review" });
  });
  it("leaves other rows alone, and does not read data.from for other kinds", () => {
    expect(notificationDestination({ kind: "announcement", link: "/weekly-review", data: { from: "2026-12-07" } })).toEqual({ to: "/weekly-review" });
    expect(notificationDestination({ ...recap, link: "/plan" })).toEqual({ to: "/plan" });
    expect(notificationDestination({ ...recap, link: "/nope" })).toEqual({ to: "/overview" });
  });
});
