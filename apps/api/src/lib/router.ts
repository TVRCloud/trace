import { OpenAPIHono } from "@hono/zod-openapi";
import type { Bindings } from "../env";

export type AppEnv = { Bindings: Bindings };

/**
 * A router for one feature module. Invalid input gets one consistent 400 shape
 * across every route instead of each handler formatting its own errors.
 */
export function createRouter() {
  return new OpenAPIHono<AppEnv>({
    defaultHook: (result, c) => {
      if (!result.success) {
        return c.json(
          {
            error: "invalid_request",
            issues: result.error.issues.map((issue) => ({
              path: issue.path.join("."),
              message: issue.message,
            })),
          },
          400,
        );
      }
    },
  });
}
