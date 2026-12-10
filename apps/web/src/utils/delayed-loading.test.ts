import { describe, expect, it } from "vitest";
import { nextLoadingState } from "./delayed-loading";

describe("nextLoadingState", () => {
  it("shows nothing for the first 300 ms", () => {
    expect(nextLoadingState({ loading: true, shownAt: null, now: 0 })).toEqual({ show: true, waitMs: 300 });
  });

  it("keeps a shown indicator at least 500 ms", () => {
    expect(nextLoadingState({ loading: false, shownAt: 1000, now: 1100 })).toEqual({ show: false, waitMs: 400 });
    expect(nextLoadingState({ loading: false, shownAt: 1000, now: 2000 })).toEqual({ show: false, waitMs: 0 });
  });

  it("does nothing when nothing changes", () => {
    expect(nextLoadingState({ loading: true, shownAt: 5, now: 10 }).waitMs).toBeNull();
    expect(nextLoadingState({ loading: false, shownAt: null, now: 10 }).waitMs).toBeNull();
  });
});
