import type { ExecutionContext, ScheduledController } from "@cloudflare/workers-types";
import type { Bindings } from "../env";
import { log } from "../lib/telemetry/log";
import { createReporter } from "../lib/telemetry/reporter";
import { NOTIFY_CRON, NOTIFY_WORST_QUERIES, createNotifications } from "../modules/notifications/notifications.cron";
import { sendNotifications } from "../modules/notifications/notifications.push";
import { postDueSeries } from "../modules/recurring/recurring.cron";

/**
 * Entry point for the Cron Triggers: the half-hourly expression runs the recurring jobs, and the one at minutes 15 and 45
 * (NOTIFY_CRON) the notifications, each with its own CPU and subrequest budget (ADR 0038). Each job checks whether it's due for each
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
    // The send step runs after the create step in the same run and is told how many queries that one used, so the whole
    // run stays within the subrequest limit. If the create step throws, the send step still runs for what is waiting.
    let used = NOTIFY_WORST_QUERIES;
    await runJob("notifications.create", env, ctx, async () => {
      const result = await createNotifications(env.DB);
      used = result.queries;
      if (result.created > 0) log("info", "notifications.created", { ...result });
    });
    await runJob("notifications.send", env, ctx, async () => {
      const { configured, ...counts } = await sendNotifications(env.DB, env, used);
      if (configured && counts.rows > 0) log("info", "notify.sent", counts);
    });
    return;
  }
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
