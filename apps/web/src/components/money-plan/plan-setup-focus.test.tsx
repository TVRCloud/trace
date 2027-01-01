// @vitest-environment jsdom
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, render } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { PlanSetupForm } from "./plan-setup-form";

afterEach(cleanup);

const saved = { settings: { monthlyIncome: null, split: null, dailyLimit: null, weeklyLimit: null } as never, categories: [], accounts: [] };
const form = (focus?: "weekly") =>
  render(
    <QueryClientProvider client={new QueryClient()}>
      <PlanSetupForm saved={saved} average={null} focus={focus} onDone={() => {}} />
    </QueryClientProvider>,
  );

describe("PlanSetupForm focus", () => {
  it("starts on the weekly amount and scrolls to it when asked", () => {
    const scroll = vi.fn();
    Element.prototype.scrollIntoView = scroll;
    form("weekly");
    expect(document.activeElement?.id).toBe("plan-weekly");
    expect(scroll).toHaveBeenCalledWith({ block: "center" });
  });
  it("takes no focus otherwise", () => {
    form();
    expect(document.activeElement).toBe(document.body);
  });
});
