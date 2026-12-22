import { describe, expect, it } from "vitest";
import { searchShortcut } from "./shortcut";

describe("searchShortcut", () => {
  it("uses the command key on Apple platforms and Ctrl elsewhere", () => {
    expect(searchShortcut("MacIntel")).toBe("⌘K");
    expect(searchShortcut("iPhone")).toBe("⌘K");
    expect(searchShortcut("Win32")).toBe("Ctrl K");
    expect(searchShortcut("Linux x86_64")).toBe("Ctrl K");
  });
});
