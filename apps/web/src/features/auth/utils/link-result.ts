import { AuthErrorCode } from "@trace/shared/errors";

// What the email links lead to (ADR 0034). Pure, so the pages only render.

export type VerifyResult = "verified" | "expired" | "invalid";

/**
 * The verification outcome from /verify-email's query string: Better Auth
 * redirects there with nothing on success, or `?error=<code>` when the link
 * is old (TOKEN_EXPIRED) or wrong (INVALID_TOKEN, USER_NOT_FOUND, …).
 */
export function verifyResult(error: unknown): VerifyResult {
  if (error === undefined || error === null || error === "") return "verified";
  return error === AuthErrorCode.TOKEN_EXPIRED ? "expired" : "invalid";
}

/** The reset token from /reset-password's query string, or null when there's no usable one. */
export function resetToken(token: unknown): string | null {
  return typeof token === "string" && /^[A-Za-z0-9_-]{8,200}$/.test(token) ? token : null;
}

/** True when the reset was refused because the link is wrong, used or past its hour. */
export function isLinkProblem(code: unknown): boolean {
  return code === AuthErrorCode.INVALID_TOKEN || code === AuthErrorCode.TOKEN_EXPIRED;
}
