import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

// The scroll model (design.md, Layout and responsiveness): the page scrolls; the side panel sticks and scrolls its own
// content without moving the page; dialogs keep their scroll to themselves. These rules live in class names and
// navigate options, so they are checked in the source.
const read = (path: string) => readFileSync(new URL(path, import.meta.url), "utf8");

describe("side panel scroll model", () => {
  const panel = read("./detail-panel.tsx");

  it("sticks, scrolls its own content and keeps that scroll from the page", () => {
    expect(panel).toMatch(/className="sticky top-6 overflow-y-auto overscroll-contain /);
  });

  it("is never taller than what is left of the window", () => {
    expect(panel).toContain("useStickyFit(ref)");
    expect(panel).toContain('maxHeight: "calc(100dvh - var(--panel-top, 1.5rem) - 1.5rem)"');
  });

  it("keeps its title, close button and the discard question in view while its content scrolls", () => {
    expect(panel).toMatch(/<header className="sticky top-0 z-10 bg-card/);
    expect(panel.indexOf("<DiscardNotice")).toBeLessThan(panel.indexOf("</header>"));
  });

  it("starts a newly opened item at its top", () => {
    expect(panel).toMatch(/scrollTo\(\{ top: 0 \}\);\s*\}, \[itemKey\]\)/);
  });
});

describe("pages with a side panel", () => {
  it("open and close a transaction without scrolling the list to the top", () => {
    const page = read("../../features/transactions/components/transactions-page.tsx");
    expect(page).toMatch(/navigate\(\{ search: [^\n]*open: id[^\n]*resetScroll: false/);
  });

  it.each(["../../features/plan/components/plan-page.tsx", "../../features/accounts/components/accounts-page.tsx"])(
    "%s renders the panel as a grid child, not inside a wrapper it can't stick in",
    (path) => {
      const page = read(path);
      // The line before <DetailPanel is the condition that shows it, not a wrapping element.
      const before = page.slice(0, page.indexOf("<DetailPanel")).trimEnd().split("\n").at(-1) ?? "";
      expect(before).toMatch(/\? \($/);
    },
  );
});

describe("dialogs", () => {
  it.each(["./detail-dialog.tsx", "./new-entry-dialog.tsx"])("%s keeps its scroll from the page behind", (path) => {
    expect(read(path)).toMatch(/max-h-\[92dvh\][^"]*overflow-y-auto overscroll-contain/);
  });
});
