import type { D1Database } from "@cloudflare/workers-types";
import { userRateLimitKeys } from "./rate-limit";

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

/**
 * After the user row is gone (its cascade removed everything with a user_id): the rows that name the person without
 * a foreign key. Their rate_limit counters (write limits, mail caps, keyed by user id) and their verification rows
 * (a password reset or delete token holds the user id as its value; anything keyed by the address). One batch.
 */
export async function forgetUser(d1: D1Database, user: { id: string; email: string }): Promise<void> {
  const keys = userRateLimitKeys(user.id);
  await d1.batch([
    d1.prepare(`delete from rate_limit where key in (${keys.map(() => "?").join(", ")})`).bind(...keys),
    d1.prepare("delete from verification where value = ?1 or identifier = ?2").bind(user.id, user.email.toLowerCase()),
  ]);
}
