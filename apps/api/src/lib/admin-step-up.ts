import { adminStepUp } from "@trace/db";
import { isAdminRole, STEP_UP_MINUTES } from "@trace/shared";
import type { BetterAuthPlugin } from "better-auth";
import { APIError, createAuthEndpoint, sessionMiddleware } from "better-auth/api";
import { z } from "zod";
import type { Bindings } from "../env";
import { recordAudit } from "./admin";
import { createDb } from "./db";
import { log } from "./telemetry/log";

export const STEP_UP_PATH = "/admin/step-up";

/**
 * POST /api/auth/admin/step-up { password }: an admin confirms their password
 * before making changes (ADR 0021). Lives inside Better Auth so it gets the
 * session check, the origin check and the D1 rate limiter (5 tries per 5
 * minutes per IP). The role is read from the database, not the cookie cache.
 * Success lets this session make changes for STEP_UP_MINUTES; both outcomes
 * go to the activity log.
 */
export const adminStepUpPlugin = (env: Bindings) =>
  ({
    id: "admin-step-up",
    endpoints: {
      adminStepUp: createAuthEndpoint(
        STEP_UP_PATH,
        { method: "POST", body: z.object({ password: z.string().min(1).max(128) }), use: [sessionMiddleware] },
        async (ctx) => {
          const { session } = ctx.context.session;
          const user = await ctx.context.internalAdapter.findUserById(session.userId);
          if (!user || !isAdminRole((user as { role?: unknown }).role)) {
            log("warn", "admin.denied", { path: STEP_UP_PATH });
            throw new APIError("FORBIDDEN", { code: "FORBIDDEN", message: "You don't have access to the admin area." });
          }
          const accounts = await ctx.context.internalAdapter.findAccounts(user.id);
          const hash = accounts.find((a) => a.providerId === "credential")?.password;
          const ok = !!hash && (await ctx.context.password.verify({ hash, password: ctx.body.password }));
          if (!ok) {
            await recordAudit(env, { action: "step_up.failure", actorId: user.id });
            log("warn", "admin.step_up", { outcome: "failure" });
            throw new APIError("UNAUTHORIZED", { code: "INVALID_PASSWORD", message: "That password isn't right." });
          }
          const verifiedAt = Date.now();
          await createDb(env.DB)
            .insert(adminStepUp)
            .values({ sessionId: session.id, verifiedAt })
            .onConflictDoUpdate({ target: adminStepUp.sessionId, set: { verifiedAt } });
          await recordAudit(env, { action: "step_up.success", actorId: user.id });
          log("info", "admin.step_up", { outcome: "success" });
          return ctx.json({ until: verifiedAt + STEP_UP_MINUTES * 60_000 });
        },
      ),
    },
    rateLimit: [{ window: 300, max: 5, pathMatcher: (path) => path === STEP_UP_PATH }],
  }) satisfies BetterAuthPlugin;
