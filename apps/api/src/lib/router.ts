import { OpenAPIHono } from "@hono/zod-openapi";
import { ErrorCode } from "@trace/shared";
import type { Bindings } from "../env";
import { apiError } from "./errors";

export type AppEnv = { Bindings: Bindings };

/**
 * A router for one feature module. Invalid input gets the shared error shape
 * (ADR 0016) across every route instead of each handler formatting its own.
 * Pass `Variables` when the module's middleware sets some (requireAuth sets
 * `user` and `session`: `createRouter<AuthVariables>()`).
 */
export function createRouter<Variables extends object = never>() {
  return new OpenAPIHono<[Variables] extends [never] ? AppEnv : { Bindings: Bindings; Variables: Variables }>({
    defaultHook: (result, c) => {
      if (!result.success) {
        return apiError(
          c,
          400,
          ErrorCode.VALIDATION_ERROR,
          undefined,
          result.error.issues.map((issue) => ({
            path: issue.path.join("."),
            message: issue.message,
          })),
        );
      }
    },
  });
}
