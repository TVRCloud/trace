import type { ExecutionContext, ScheduledController } from "@cloudflare/workers-types";
import type { Bindings } from "../env";
import { pruneIdempotencyKeys } from "../lib/idempotency";
import { log } from "../lib/telemetry/log";
import { createReporter } from "../lib/telemetry/reporter";
import { NOTIFY_CRON, createNotifications } from "../modules/notifications/notifications.cron";
import { PUSH_CRON, sendNotifications } from "../modules/notifications/notifications.push";
import { postDueSeries } from "../modules/recurring/recurring.cron";

/**
 * Entry point for the Cron Triggers: the half-hourly expression runs the recurring jobs, the one at minutes 15 and 45
 * (NOTIFY_CRON) makes the notifications, and the one every minute (PUSH_CRON) pushes them, each with its own CPU and subrequest budget (ADR 0038). Each job checks whether it's due for each
 * user's local time, so one cron covers jobs like "21:00 in the user's time zone". Keep each run within the
 * free-plan CPU limit.
 */
export async function runScheduledJobs(
  controller: ScheduledController,
  env: Bindings,
  ctx: ExecutionContext,
): Promise<void> {
  // Jobs are added here as features ship. Wrap each in runJob so a failure
  // is logged and reported without stopping the others.
  if (controller.cron === NOTIFY_CRON) {
    await runJob("notifications.create", env, ctx, async () => {
      const result = await createNotifications(env.DB);
      if (result.created > 0) log("info", "notifications.created", { ...result });
    });
    return;
  }
  // Pushes go out from their own run every minute, with a whole budget of its own and no overlap with the create run.
  if (controller.cron === PUSH_CRON) {
    await runJob("notifications.send", env, ctx, async () => {
      const { configured, ...counts } = await sendNotifications(env.DB, env);
      if (configured && counts.rows > 0) log("info", "notify.sent", counts);
    });
    return;
  }
  await runJob("recurring.post", env, ctx, async () => {
    const result = await postDueSeries(env.DB);
    if (result.posted > 0) log("info", "recurring.posted", { ...result });
  });
  // Answers kept for Idempotency-Key retries expire after 24 hours; one bounded delete a run.
  await runJob("idempotency.prune", env, ctx, async () => {
    const removed = await pruneIdempotencyKeys(env.DB);
    if (removed > 0) log("info", "idempotency.pruned", { removed });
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
