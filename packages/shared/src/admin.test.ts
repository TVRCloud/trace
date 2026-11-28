import { describe, expect, it } from "vitest";
import { can, isAdminRole, permissionsFor } from "./admin";

describe("admin permissions", () => {
  it("grants admins every permission and users none", () => {
    expect(can("admin", "config.write")).toBe(true);
    expect(can("user", "config.read")).toBe(false);
    expect(isAdminRole("admin")).toBe(true);
  });

  it("denies unknown or missing roles", () => {
    expect(permissionsFor("superuser")).toEqual([]);
    expect(permissionsFor(undefined)).toEqual([]);
    expect(isAdminRole("toString")).toBe(false);
  });
});
