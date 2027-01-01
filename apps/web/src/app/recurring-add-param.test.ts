import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/api-client", () => ({ api: {} }));
const { Route } = await import("../routes/_app/recurring");

const read = Route.options.validateSearch as (search: Record<string, unknown>) => { add?: string };

describe("/recurring?add=", () => {
  it("opens the new bill form for add=bill, and ignores anything else", () => {
    expect(read({ add: "bill" })).toEqual({ add: "bill" });
    for (const add of ["bills", "bank", 1, undefined]) expect(read({ add })).toEqual({});
  });
});
