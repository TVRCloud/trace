// @vitest-environment jsdom
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { ReviewBanner } from "./review-banner";

const shell = { reviewCount: 0, reviewKnown: true };
vi.mock("@tanstack/react-router", () => ({ Link: ({ children, to }: { children: React.ReactNode; to: string }) => <a href={to}>{children}</a> }));
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => shell }));

afterEach(() => {
  cleanup();
  Object.assign(shell, { reviewCount: 0, reviewKnown: true });
});

describe("ReviewBanner", () => {
  it("counts what waits", () => {
    shell.reviewCount = 3;
    render(<ReviewBanner />);
    expect(screen.getByRole("link").textContent).toContain("3 payments to review");
  });
  it("keeps a quiet door to Review when nothing waits", () => {
    render(<ReviewBanner />);
    expect(screen.getByRole("link").textContent).toContain("No payments to review");
    expect(screen.getByRole("link").getAttribute("href")).toBe("/review");
  });
  it("claims nothing until the count is known", () => {
    shell.reviewKnown = false;
    const { container } = render(<ReviewBanner />);
    expect(screen.queryByRole("link")).toBeNull();
    expect(container.textContent).toBe("");
  });
});
