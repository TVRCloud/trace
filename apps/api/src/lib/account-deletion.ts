import { isAdminRole } from "@trace/shared/admin";

// Deleting an account (issue #43, ADR 0031). The rules live here as pure
// functions so they are tested without Better Auth.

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

/** True when deleting this user would leave the app with no admin. */
export function wouldOrphanAdmins(role: unknown, adminCount: number): boolean {
  return isAdminRole(role) && adminCount <= 1;
}
