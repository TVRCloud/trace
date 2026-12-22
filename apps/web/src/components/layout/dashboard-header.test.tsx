// @vitest-environment jsdom
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { DashboardHeader } from "./dashboard-header";

vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ user: { name: "Asha Rao", email: "a@b.c" }, openSearch: vi.fn() }) }));
vi.mock("@/components/navigation/notifications-bell", () => ({ NotificationsBell: () => <a href="/notifications" aria-label="Notifications" /> }));
vi.mock("@/components/navigation/user-menu-trigger", () => ({ UserMenuTrigger: ({ trigger }: { trigger: React.ReactNode }) => <>{trigger}</> }));

afterEach(cleanup);

describe("Home header (one morphing element)", () => {
  it("renders a single set of controls and the greeting as the h1", () => {
    const { container } = render(<DashboardHeader title="Good morning, Asha" summary="x" dateText="Today" />);
    expect(screen.getAllByRole("heading", { level: 1 })).toHaveLength(1);
    expect(screen.getByRole("heading", { level: 1 }).textContent).toBe("Good morning, Asha");
    expect(screen.getAllByRole("button", { name: "Search" })).toHaveLength(1);
    expect(screen.getAllByRole("link", { name: "Notifications" })).toHaveLength(1);
    expect(screen.getAllByRole("button", { name: /^Account menu/ })).toHaveLength(1);
    expect(container.querySelectorAll("[inert], [aria-hidden='true'] button, [aria-hidden='true'] a")).toHaveLength(0);
  });
});
