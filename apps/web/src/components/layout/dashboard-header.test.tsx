// @vitest-environment jsdom
import { act, cleanup, render } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { DashboardHeader } from "./dashboard-header";

vi.mock("@/components/ui/sidebar", () => ({ useSidebar: () => ({ setOpenMobile: vi.fn() }) }));
vi.mock("@/components/layout/shell-context", () => ({ useShell: () => ({ user: { name: "Asha Rao", email: "a@b.c" }, openSearch: vi.fn() }) }));
vi.mock("@/components/navigation/notifications-bell", () => ({ NotificationsBell: () => <button type="button" aria-label="Notifications" /> }));
vi.mock("@/components/navigation/user-menu-trigger", () => ({ UserMenuTrigger: ({ trigger }: { trigger: React.ReactNode }) => <>{trigger}</> }));

let callback: IntersectionObserverCallback;
beforeEach(() => {
  vi.stubGlobal(
    "IntersectionObserver",
    class {
      constructor(cb: IntersectionObserverCallback) {
        callback = cb;
      }
      observe() {}
      disconnect() {}
    },
  );
});
afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

const bar = (c: HTMLElement) => c.querySelector<HTMLElement>("[data-shown]")!;

describe("Home header collapse", () => {
  it("keeps the compact bar inert while the large header is in view and activates it once it is out", () => {
    const { container } = render(<DashboardHeader title="Good morning, Asha" summary="x" dateText="Today" />);
    expect(bar(container).hasAttribute("inert")).toBe(true);
    expect(bar(container).getAttribute("aria-hidden")).toBe("true");
    act(() => callback([{ isIntersecting: false } as IntersectionObserverEntry], {} as IntersectionObserver));
    expect(bar(container).hasAttribute("inert")).toBe(false);
    expect(bar(container).getAttribute("aria-hidden")).toBe("false");
    act(() => callback([{ isIntersecting: true } as IntersectionObserverEntry], {} as IntersectionObserver));
    expect(bar(container).hasAttribute("inert")).toBe(true);
  });
});
