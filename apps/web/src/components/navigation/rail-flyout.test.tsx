// @vitest-environment jsdom
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { Shield, Users } from "lucide-react";
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import type { NavItem } from "./nav-items";
import { RailFlyout } from "./rail-flyout";
import { FLYOUT_CLOSE_DELAY_MS, FLYOUT_OPEN_DELAY_MS, useFlyoutController } from "./use-flyout-controller";

vi.mock("@tanstack/react-router", () => ({
  Link: ({ to, children, ...rest }: { to: string; children: React.ReactNode }) => (
    <a href={to} {...rest}>
      {children}
    </a>
  ),
}));

const items = [
  { to: "/admin", label: "Dashboard", icon: Shield, description: "" },
  { to: "/admin/users", label: "Users", icon: Users, description: "" },
] as unknown as NavItem[];

function Rail() {
  const flyout = useFlyoutController();
  return (
    <div>
      {["admin", "other"].map((id) => (
        <RailFlyout key={id} id={id} label={id === "admin" ? "Admin" : "Other"} items={items} pathname="/admin" controller={flyout}>
          <button type="button" aria-label={`${id} icon`} aria-haspopup="menu" aria-expanded={flyout.openId === id} {...flyout.anchorProps(id)} />
        </RailFlyout>
      ))}
      <a href="/home" onMouseEnter={flyout.closeNow}>
        Home
      </a>
    </div>
  );
}

const icon = (id: string) => screen.getByLabelText(`${id} icon`);
const flyoutOpen = (name: string) => screen.queryByRole("navigation", { name }) !== null;
const advance = (ms: number) => act(() => void vi.advanceTimersByTime(ms));

beforeAll(() => {
  vi.stubGlobal("ResizeObserver", class { observe() {} unobserve() {} disconnect() {} });
});
beforeEach(() => {
  vi.useFakeTimers();
  render(<Rail />);
});
afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

describe("rail hover flyouts", () => {
  it("opens after the pointer rests, not on a quick pass", () => {
    fireEvent.mouseEnter(icon("admin"));
    advance(FLYOUT_OPEN_DELAY_MS - 10);
    expect(flyoutOpen("Admin")).toBe(false);
    fireEvent.mouseLeave(icon("admin"));
    advance(FLYOUT_OPEN_DELAY_MS);
    expect(flyoutOpen("Admin")).toBe(false);
    fireEvent.mouseEnter(icon("admin"));
    advance(FLYOUT_OPEN_DELAY_MS);
    expect(flyoutOpen("Admin")).toBe(true);
    expect(icon("admin").getAttribute("aria-expanded")).toBe("true");
    expect(screen.getByText("Users").closest("a")?.getAttribute("href")).toBe("/admin/users");
    expect(screen.getByText("Dashboard").closest("a")?.getAttribute("aria-current")).toBe("page");
  });

  it("switches at once when another flyout is open", () => {
    fireEvent.mouseEnter(icon("admin"));
    advance(FLYOUT_OPEN_DELAY_MS);
    fireEvent.mouseLeave(icon("admin"));
    fireEvent.mouseEnter(icon("other"));
    expect(flyoutOpen("Other")).toBe(true);
    expect(flyoutOpen("Admin")).toBe(false);
  });

  it("stays open while the pointer is inside it, closes shortly after leaving", () => {
    fireEvent.mouseEnter(icon("admin"));
    advance(FLYOUT_OPEN_DELAY_MS);
    fireEvent.mouseLeave(icon("admin"));
    const nav = screen.getByRole("navigation", { name: "Admin" });
    const panel = nav.parentElement as HTMLElement;
    advance(FLYOUT_CLOSE_DELAY_MS - 20);
    fireEvent.mouseEnter(panel);
    advance(FLYOUT_CLOSE_DELAY_MS * 3);
    expect(flyoutOpen("Admin")).toBe(true);
    fireEvent.mouseLeave(panel);
    advance(FLYOUT_CLOSE_DELAY_MS - 20);
    expect(flyoutOpen("Admin")).toBe(true);
    advance(40);
    expect(flyoutOpen("Admin")).toBe(false);
  });

  it("closes at once when a plain link is hovered", () => {
    fireEvent.mouseEnter(icon("admin"));
    advance(FLYOUT_OPEN_DELAY_MS);
    fireEvent.mouseEnter(screen.getByText("Home"));
    expect(flyoutOpen("Admin")).toBe(false);
  });

  it("keeps a hover-opened flyout open on click, without moving focus", () => {
    fireEvent.mouseEnter(icon("admin"));
    advance(FLYOUT_OPEN_DELAY_MS);
    icon("admin").focus();
    fireEvent.click(icon("admin"));
    advance(1);
    expect(flyoutOpen("Admin")).toBe(true);
    expect(document.activeElement).toBe(icon("admin"));
  });

  it("opens on click (touch, keyboard) and closes on Escape", () => {
    fireEvent.click(icon("admin"));
    expect(flyoutOpen("Admin")).toBe(true);
    fireEvent.keyDown(document.activeElement ?? document.body, { key: "Escape" });
    advance(1);
    expect(flyoutOpen("Admin")).toBe(false);
  });
});
