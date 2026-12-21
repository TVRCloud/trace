import type { ExecutionContext, ScheduledController } from "@cloudflare/workers-types";
import { beforeEach, describe, expect, it, vi } from "vitest";
import type { Bindings } from "../env";

// Each cron expression runs its own job, so each has its own CPU and query budget (ADR 0038).

const recurring = vi.hoisted(() => vi.fn(async () => ({ series: 0, posted: 0, failed: 0, blocked: 0, queries: 2 })));
const notify = vi.hoisted(() => vi.fn(async () => ({ zones: 1, candidates: 0, queries: 1, created: 0 })));
const send = vi.hoisted(() => vi.fn(async (..._args: unknown[]) => ({ configured: true, rows: 0 })));
vi.mock("../modules/notifications/notifications.push", async (original) => ({ ...(await original<typeof import("../modules/notifications/notifications.push")>()), sendNotifications: send }));
vi.mock("../lib/idempotency", async (original) => ({ ...(await original<typeof import("../lib/idempotency")>()), pruneIdempotencyKeys: vi.fn(async () => 0) }));
vi.mock("../modules/recurring/recurring.cron", () => ({ postDueSeries: recurring }));
vi.mock("../modules/notifications/notifications.cron", async (original) => ({ ...(await original<typeof import("../modules/notifications/notifications.cron")>()), createNotifications: notify }));

const { runScheduledJobs } = await import("./index");
const env = { DB: {} } as Bindings;
const ctx = { waitUntil: () => {}, passThroughOnException: () => {}, props: {} } as unknown as ExecutionContext;
const controller = (cron: string) => ({ cron, scheduledTime: 0, noRetry: () => {} }) as unknown as ScheduledController;

beforeEach(() => {
  recurring.mockClear();
  notify.mockClear();
  send.mockClear();
});

describe("runScheduledJobs", () => {
  it("runs only the notifications job on its own expression", async () => {
    await runScheduledJobs(controller("15,45 * * * *"), env, ctx);
    expect(notify).toHaveBeenCalledTimes(1);
    expect(recurring).not.toHaveBeenCalled();
  });

  it("the create run does not send, so two runs never push the same row", async () => {
    await runScheduledJobs(controller("15,45 * * * *"), env, ctx);
    expect(send).not.toHaveBeenCalled();
  });

  it("the minute run only sends: no create, no recurring", async () => {
    await runScheduledJobs(controller("* * * * *"), env, ctx);
    expect(send).toHaveBeenCalledTimes(1);
    expect(notify).not.toHaveBeenCalled();
    expect(recurring).not.toHaveBeenCalled();
  });

  it("a failing send run is caught, not thrown", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    send.mockRejectedValueOnce(new Error("boom"));
    await expect(runScheduledJobs(controller("* * * * *"), env, ctx)).resolves.toBeUndefined();
  });

  it("runs only the recurring job on the half-hourly expression", async () => {
    await runScheduledJobs(controller("*/30 * * * *"), env, ctx);
    expect(recurring).toHaveBeenCalledTimes(1);
    expect(notify).not.toHaveBeenCalled();
  });

  it("a failing notifications run is caught, not thrown", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    notify.mockRejectedValueOnce(new Error("boom"));
    await expect(runScheduledJobs(controller("15,45 * * * *"), env, ctx)).resolves.toBeUndefined();
  });

  it("the wrangler config lists all three expressions", async () => {
    const { readFileSync } = await import("node:fs");
    const config = readFileSync(new URL("../../wrangler.jsonc", import.meta.url).pathname, "utf8");
    expect(config).toContain('"*/30 * * * *"');
    expect(config).toContain('"15,45 * * * *"');
    expect(config).toContain('"* * * * *"');
  });
});
