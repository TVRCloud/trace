import type { ExecutionContext, ScheduledController } from "@cloudflare/workers-types";
import type { Bindings } from "../env";

/**
 * Entry point for the single Cron Trigger (every 30 minutes). Each job checks
 * whether it's due for each user's local time, so one cron covers jobs like
 * "21:00 in the user's time zone". Keep each run within the free-plan CPU limit.
 */
export async function runScheduledJobs(
  _controller: ScheduledController,
  _env: Bindings,
  _ctx: ExecutionContext,
): Promise<void> {
  // Jobs are added here as features ship.
}
