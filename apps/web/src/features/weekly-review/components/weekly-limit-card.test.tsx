// @vitest-environment jsdom
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { WeeklyLimitCard } from "./weekly-limit-card";

vi.mock("@tanstack/react-router", () => ({ Link: ({ children, to, search }: { children: React.ReactNode; to: string; search?: Record<string, string> }) => <a href={search ? `${to}?${new URLSearchParams(search)}` : to}>{children}</a> }));
vi.mock("@tanstack/react-query", () => ({ useQuery: () => ({ data: { weeklyLimit: 500_000 } }), queryOptions: (o: unknown) => o }));
vi.mock("@/hooks/use-hide-balance", () => ({ useHideBalance: () => ({ hidden: false, mask: (t: string) => t }) }));

afterEach(cleanup);

describe("WeeklyLimitCard", () => {
  it("links the running week to the weekly amount in plan setup", () => {
    render(<WeeklyLimitCard spent={120_000} />);
    expect(screen.getByRole("link", { name: "Change it" }).getAttribute("href")).toBe("/plan?setup=weekly");
  });
  it("offers no change on an earlier week", () => {
    render(<WeeklyLimitCard spent={120_000} current={false} />);
    expect(screen.queryByRole("link")).toBeNull();
  });
});
