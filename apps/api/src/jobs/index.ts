import type { ExecutionContext, ScheduledController } from "@cloudflare/workers-types";
import type { Bindings } from "../env";
import { log } from "../lib/telemetry/log";
import { createReporter } from "../lib/telemetry/reporter";
import { postDueSeries } from "../modules/recurring/recurring.service";

/**
 * Entry point for the single Cron Trigger (every 30 minutes). Each job checks
 * whether it's due for each user's local time, so one cron covers jobs like
 * "21:00 in the user's time zone". Keep each run within the free-plan CPU limit.
 */
export async function runScheduledJobs(
  _controller: ScheduledController,
  env: Bindings,
  ctx: ExecutionContext,
): Promise<void> {
  // Jobs are added here as features ship. Wrap each in runJob so a failure
  // is logged and reported without stopping the others.
  await runJob("recurring.post", env, ctx, async () => {
    const result = await postDueSeries(env.DB);
    if (result.posted > 0) log("info", "recurring.posted", { ...result });
  });
}

/** Runs one job; a failure is logged (redacted) and sent to the error tracker, and the next job still runs. */
export async function runJob(name: string, env: Bindings, ctx: ExecutionContext, job: () => Promise<void>) {
  try {
    await job();
  } catch (error) {
    log("error", "job.failed", { job: name, error });
    createReporter(env, (p) => ctx.waitUntil(p)).captureError(error, { route: `job:${name}`, tags: { job: name } });
  }
}
