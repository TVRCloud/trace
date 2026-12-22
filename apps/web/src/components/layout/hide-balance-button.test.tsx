// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HideBalanceButton } from "./hide-balance-button";
import { PageHeader } from "./page-header";
import { getHidden, setHidden } from "@/lib/hide-balance-store";

vi.mock("@tanstack/react-router", () => ({ Link: ({ children }: { children: React.ReactNode }) => <a>{children}</a> }));
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ user: { name: "Test", email: "t@example.com" } }) }));
vi.mock("@/components/navigation/user-menu-trigger", () => ({ UserMenuTrigger: ({ trigger }: { trigger: React.ReactNode }) => trigger }));
vi.mock("@/components/navigation/notifications-bell", () => ({ NotificationsBell: () => <button type="button" aria-label="Notifications" /> }));

afterEach(() => {
  cleanup();
  setHidden(false);
});

describe("hide balance in the page header", () => {
  it("shows the eye on a money page and not otherwise", () => {
    render(<PageHeader money title="Accounts" />);
    expect(screen.getByRole("button", { name: "Hide balance" })).toBeTruthy();
    cleanup();
    render(<PageHeader title="Settings" />);
    expect(screen.queryByRole("button", { name: "Hide balance" })).toBeNull();
  });

  it("toggles the store and keeps aria-pressed and the title in step", () => {
    render(<HideBalanceButton />);
    const eye = screen.getByRole("button", { name: "Hide balance" });
    expect(eye.getAttribute("aria-pressed")).toBe("false");
    expect(eye.getAttribute("title")).toBe("Hide balance");
    fireEvent.click(eye);
    expect(getHidden()).toBe(true);
    expect(eye.getAttribute("aria-pressed")).toBe("true");
    expect(eye.getAttribute("title")).toBe("Show balance");
    fireEvent.click(eye);
    expect(getHidden()).toBe(false);
  });
});
