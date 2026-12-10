import type { D1Database } from "@cloudflare/workers-types";

// Deleting an account (issue #43, ADR 0031). The request rules are pure
// functions, tested without Better Auth; the last-admin guard is one statement.

export const DELETE_USER_PATH = "/delete-user";

export const DELETE_ACCOUNT_ERROR = {
  PASSWORD_REQUIRED: { code: "PASSWORD_REQUIRED", message: "Enter your password to delete your account." },
  ONLY_ADMIN: {
    code: "ONLY_ADMIN",
    message: "You are the only admin. Make someone else an admin before deleting this account, so the admin controls are not left without an owner.",
  },
} as const;

/**
 * What Better Auth's /delete-user would let through that we do not: it accepts
 * a fresh session instead of a password, and a verification token. Here the
 * password is always required (fresh re-authentication) and no token flow exists.
 */
export function deleteRequestProblem(path: string, body: unknown): (typeof DELETE_ACCOUNT_ERROR)["PASSWORD_REQUIRED"] | null {
  if (path !== DELETE_USER_PATH) return null;
  const { password, token } = (body ?? {}) as { password?: unknown; token?: unknown };
  if (typeof password !== "string" || password.length === 0 || token !== undefined) return DELETE_ACCOUNT_ERROR.PASSWORD_REQUIRED;
  return null;
}

/**
 * Turns an admin into a normal user only while another admin exists, in one guarded statement, so two admins
 * deleting their accounts at the same moment cannot leave the app with none. False when this is the last admin
 * (or not an admin at all): the delete is refused.
 */
export async function stepDownAdmin(d1: D1Database, userId: string): Promise<boolean> {
  const result = await d1
    .prepare(
      `update user set role = 'user'
        where id = ?1 and role = 'admin'
          and exists (select 1 from user other where other.role = 'admin' and other.id <> ?1)`,
    )
    .bind(userId)
    .run();
  return result.meta.changes > 0;
}
