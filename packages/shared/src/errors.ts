// The one error shape every Trace API response uses (ADR 0016), for our routes
// and Better Auth's alike: { code, message, issues? }. Clients branch on `code`
// and may show `message`; `issues` only comes with VALIDATION_ERROR.

/** Codes our own routes return. Better Auth adds its own (e.g. INVALID_EMAIL_OR_PASSWORD). */
export const ErrorCode = {
  VALIDATION_ERROR: "VALIDATION_ERROR",
  UNAUTHORIZED: "UNAUTHORIZED",
  SESSION_NOT_FRESH: "SESSION_NOT_FRESH",
  FORBIDDEN: "FORBIDDEN",
  NOT_FOUND: "NOT_FOUND",
  CONFLICT: "CONFLICT",
  /** The record is used elsewhere (an account with transactions); archive it instead. */
  IN_USE: "IN_USE",
  /** A per-user limit is reached (ACCOUNTS_MAX). */
  LIMIT_REACHED: "LIMIT_REACHED",
  RATE_LIMITED: "RATE_LIMITED",
  INTERNAL_ERROR: "INTERNAL_ERROR",
} as const;

/** Better Auth codes the apps handle specially. Others still carry a readable message. */
export const AuthErrorCode = {
  INVALID_EMAIL_OR_PASSWORD: "INVALID_EMAIL_OR_PASSWORD",
  USER_ALREADY_EXISTS: "USER_ALREADY_EXISTS",
  USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL: "USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL",
  PASSWORD_TOO_SHORT: "PASSWORD_TOO_SHORT",
  PASSWORD_TOO_LONG: "PASSWORD_TOO_LONG",
  INVALID_PASSWORD: "INVALID_PASSWORD",
  INVALID_ORIGIN: "INVALID_ORIGIN",
  /** A reset link that is wrong, used or past its hour; also a bad verification link (?error= on /verify-email). */
  INVALID_TOKEN: "INVALID_TOKEN",
  /** A verification link past its 24 hours (?error= on /verify-email). */
  TOKEN_EXPIRED: "TOKEN_EXPIRED",
  /** Resend asked for an email that is already verified (400, message "Email is already verified"). */
  EMAIL_ALREADY_VERIFIED: "EMAIL_ALREADY_VERIFIED",
} as const;

export type ErrorIssue = {
  /** Field path, dot-separated (e.g. "email", "items.0.amount"). Empty for the whole request. */
  path: string;
  message: string;
};

export type ApiErrorBody = {
  code: string;
  message: string;
  issues?: ErrorIssue[];
};

export function isApiErrorBody(value: unknown): value is ApiErrorBody {
  return (
    !!value &&
    typeof value === "object" &&
    typeof (value as ApiErrorBody).code === "string" &&
    typeof (value as ApiErrorBody).message === "string"
  );
}

/** The code for a status when the source gave none. */
export function codeForStatus(status: number): string {
  if (status === 400 || status === 422) return ErrorCode.VALIDATION_ERROR;
  if (status === 401) return ErrorCode.UNAUTHORIZED;
  if (status === 403) return ErrorCode.FORBIDDEN;
  if (status === 404) return ErrorCode.NOT_FOUND;
  if (status === 409) return ErrorCode.CONFLICT;
  if (status === 429) return ErrorCode.RATE_LIMITED;
  return ErrorCode.INTERNAL_ERROR;
}

/** A readable default message for a status. */
export function messageForStatus(status: number): string {
  if (status === 400 || status === 422) return "Some details are missing or not valid.";
  if (status === 401) return "Please sign in.";
  if (status === 403) return "You can't do that.";
  if (status === 404) return "Not found.";
  if (status === 409) return "That already exists.";
  if (status === 429) return "Too many attempts. Please wait a moment and try again.";
  return "Something went wrong. Please try again.";
}
