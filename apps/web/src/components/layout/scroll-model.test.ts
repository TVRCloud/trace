import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

// The scroll model (design.md, Layout and responsiveness): the page scrolls; the detail sheet and dialogs keep their
// scroll to themselves; opening an item never changes the page's layout. These rules live in class names and navigate
// options, so they are checked in the source.
const read = (path: string) => readFileSync(new URL(path, import.meta.url), "utf8");

describe("detail dialog (the one container for an opened item)", () => {
  const dialog = read("./detail-dialog.tsx");

  it("is a right-hand sheet from 64rem, inset like the floating sidebar, full height", () => {
    expect(dialog).toContain("lg:top-[0.6rem] lg:right-[0.6rem] lg:bottom-[0.6rem]");
    expect(dialog).toContain("lg:w-[clamp(24rem,32vw,34rem)]");
    expect(dialog).toContain("slide-in-from-right-full");
  });

  it("keeps its scroll from the page behind and scrolls only its content", () => {
    expect(dialog).toMatch(/max-h-\[92dvh\]/);
    expect(dialog).toMatch(/min-h-0 flex-1 overflow-y-auto overscroll-contain/);
  });

  it("keeps its title, close button and the discard question outside the scrolling content", () => {
    expect(dialog.indexOf("<DiscardNotice")).toBeLessThan(dialog.indexOf("ref={scroller}"));
    expect(dialog.indexOf("aria-label=\"Close\"")).toBeLessThan(dialog.indexOf("ref={scroller}"));
  });

  it("starts a newly opened item at its top", () => {
    expect(dialog).toMatch(/scrollTo\(\{ top: 0 \}\);\s*\}, \[itemKey\]\)/);
  });
});

describe("pages that open items", () => {
  it("open and close a transaction without scrolling the list to the top", () => {
    const page = read("../../features/transactions/components/transactions-page.tsx");
    expect(page).toMatch(/navigate\(\{ search: [^\n]*open: id[^\n]*resetScroll: false/);
  });

  it.each([
    "../../features/transactions/components/transactions-page.tsx",
    "../../features/plan/components/plan-page.tsx",
    "../../features/recurring/components/recurring-page.tsx",
    "../../features/categories/components/categories-page.tsx",
    "../../features/accounts/components/account-dialog.tsx",
  ])("%s opens the item in the detail dialog and never changes its own grid", (path) => {
    const page = read(path);
    expect(page).toContain("<DetailDialog");
    expect(page).not.toMatch(/DetailPanel|lg:grid-cols-\[/);
  });
});

describe("dialogs", () => {
  it("new entry keeps its scroll from the page behind", () => {
    expect(read("./new-entry-dialog.tsx")).toMatch(/max-h-\[92dvh\][^"]*overflow-y-auto overscroll-contain/);
  });
});
