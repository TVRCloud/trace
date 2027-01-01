import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/api-client", () => ({ api: {} }));
const { Route } = await import("../routes/_app/accounts.index");

const read = Route.options.validateSearch as (search: Record<string, unknown>) => { add?: string };

describe("/accounts?add=", () => {
  it("takes the three account types a link can open, and ignores anything else", () => {
    for (const add of ["bank", "cash", "credit_card"]) expect(read({ add })).toEqual({ add });
    for (const add of ["card", "wallet", 1, undefined]) expect(read({ add })).toEqual({});
  });
});
