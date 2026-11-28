import type { BetterAuthPlugin } from "better-auth";
import { createAuthEndpoint } from "better-auth/api";
import { z } from "zod";

export const EMAIL_CHECK_PATH = "/sign-up/check-email";

/**
 * Lets the sign-up flow say "this email already has an account" at the email
 * step instead of after the password. Sign-up itself already reveals this
 * (422 USER_ALREADY_EXISTS), so the check adds no new exposure; it is rate
 * limited harder than sign-up (10 a minute per IP, stored in D1) to make
 * bulk lookups slow. One indexed D1 read: well inside the CPU budget.
 */
export const emailCheck = () =>
  ({
    id: "email-check",
    endpoints: {
      checkEmail: createAuthEndpoint(
        EMAIL_CHECK_PATH,
        { method: "POST", body: z.object({ email: z.email() }) },
        async (ctx) => {
          const found = await ctx.context.internalAdapter.findUserByEmail(ctx.body.email.trim().toLowerCase());
          return ctx.json({ available: !found });
        },
      ),
    },
    rateLimit: [{ window: 60, max: 10, pathMatcher: (path) => path === EMAIL_CHECK_PATH }],
  }) satisfies BetterAuthPlugin;
