import { ErrorCode, isApiErrorBody } from "@trace/shared/errors";

/** The word typed to confirm: a deliberate extra step before something that cannot be undone. */
export const DELETE_CONFIRM_WORD = "DELETE";

/** The delete button stays off until the password is filled in and the word is typed exactly. */
export function canDeleteAccount(password: string, typed: string): boolean {
  return password.length > 0 && typed.trim() === DELETE_CONFIRM_WORD;
}

const SERVER_PROBLEM = "Something went wrong on our side, so your account was not deleted. Try again in a minute.";

export type DeleteAccountProblem = { field?: "password"; message: string };

/** What the delete dialog shows for a failed request: a field error for a wrong password, otherwise one message. */
export function deleteAccountProblem(error: unknown): DeleteAccountProblem {
  if (!isApiErrorBody(error)) {
    const status = (error as { status?: number } | null)?.status;
    if (status && status >= 400) return { message: SERVER_PROBLEM };
    return { message: "Can't reach Trace, so nothing was deleted. Check your connection and try again." };
  }
  switch (error.code) {
    case "INVALID_PASSWORD":
      return { field: "password", message: "That password isn't right." };
    case "PASSWORD_REQUIRED":
      return { field: "password", message: "Enter your password to delete your account." };
    case "ONLY_ADMIN":
      return { message: error.message };
    case ErrorCode.RATE_LIMITED:
      return { message: "Too many attempts. Wait a minute and try again. Nothing was deleted." };
    case ErrorCode.UNAUTHORIZED:
      return { message: "You're signed out. Sign in again to delete your account." };
    default:
      return { message: SERVER_PROBLEM };
  }
}
