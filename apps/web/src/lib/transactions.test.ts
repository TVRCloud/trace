import { QueryClient } from "@tanstack/react-query";
import { describe, expect, it, vi } from "vitest";
// The API client reads `window` on import; these tests never call it.
vi.mock("@/lib/api-client", () => ({ api: {} }));

import { MONEY_KEYS, refreshMoney } from "./transactions";
import { OUTBOX_REFRESH } from "./outbox-senders";

describe("refreshMoney", () => {
  it("covers Review, Trends and the weekly recap, and the outbox refreshes the same keys", () => {
    const names = MONEY_KEYS.map((k) => k[0]);
    expect(names).toEqual(expect.arrayContaining(["review", "trends", "weekly-review", "plan", "budgets"]));
    expect(OUTBOX_REFRESH["transaction.create"]).toBe(MONEY_KEYS);
  });

  it("returns a promise that settles only after every refetch, so a mutation stays pending until the data is fresh", async () => {
    const client = new QueryClient();
    let finished = 0;
    vi.spyOn(client, "invalidateQueries").mockImplementation(() => new Promise<void>((r) => setTimeout(() => { finished += 1; r(); }, 10)));
    await refreshMoney(client);
    expect(finished).toBe(MONEY_KEYS.length);
  });
});
