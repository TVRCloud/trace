// @vitest-environment jsdom
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { PlanSetupForm } from "./plan-setup-form";

afterEach(cleanup);

const fresh = { monthlyIncome: null, split: null, dailyLimit: null, weeklyLimit: null };
const form = (settings: object) =>
  render(
    <QueryClientProvider client={new QueryClient()}>
      <PlanSetupForm saved={{ settings: settings as never, categories: [], accounts: [] }} average={null} onDone={() => {}} />
    </QueryClientProvider>,
  );
const details = () => screen.queryByRole("button", { name: "Choose the details (optional)" });

describe("PlanSetupForm, the first time", () => {
  it("asks for the pay and keeps the rest closed, naming the split it will use", () => {
    form(fresh);
    expect(screen.getByLabelText("Take-home pay a month")).toBeTruthy();
    expect(screen.getByText(/Trace starts with half for needs/)).toBeTruthy();
    expect(details()!.getAttribute("aria-expanded")).toBe("false");
    expect(screen.getByLabelText("My own daily amount").closest("[hidden]")).not.toBeNull();
  });

  it("opens the details when a field in them has an error", () => {
    form(fresh);
    fireEvent.change(screen.getByLabelText("My own daily amount"), { target: { value: "0" } });
    fireEvent.click(screen.getByRole("button", { name: "Start planning" }));
    expect(details()!.getAttribute("aria-expanded")).toBe("true");
    expect(document.activeElement?.id).toBe("plan-daily");
  });

  it("shows everything once a plan exists", () => {
    form({ ...fresh, monthlyIncome: 8_800_000 });
    expect(details()).toBeNull();
    expect(screen.getByLabelText("My own daily amount").closest("[hidden]")).toBeNull();
  });
});
