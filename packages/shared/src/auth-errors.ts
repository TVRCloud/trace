import { type ApiErrorBody, AuthErrorCode, ErrorCode, isApiErrorBody, messageForStatus } from "./errors";

// Turns an API error into what an auth form shows: a message per field (from
// `issues` or a known code) and/or one message for the whole form. Shared by
// web and mobile so both say the same thing.

export type FormErrors<Field extends string> = {
  fields: Partial<Record<Field, string>>;
  form?: string;
};

export function authFormErrors<Field extends string>(
  error: unknown,
  fieldNames: readonly Field[],
): FormErrors<Field> {
  const body: ApiErrorBody | undefined = isApiErrorBody(error) ? error : undefined;
  const status = (error as { status?: number } | null)?.status;
  if (!body) return { fields: {}, form: status ? messageForStatus(status) : "Can't reach Trace. Check your connection and try again." };

  const fields: Partial<Record<Field, string>> = {};
  const has = (name: string): name is Field => (fieldNames as readonly string[]).includes(name);

  switch (body.code) {
    case AuthErrorCode.INVALID_EMAIL_OR_PASSWORD:
      return { fields, form: "That email and password don't match. Check them and try again." };
    case AuthErrorCode.USER_ALREADY_EXISTS:
    case AuthErrorCode.USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL:
      if (has("email")) fields["email" as Field] = "An account with this email already exists. Sign in instead.";
      return { fields };
    case AuthErrorCode.PASSWORD_TOO_SHORT:
    case AuthErrorCode.PASSWORD_TOO_LONG:
      if (has("password")) fields["password" as Field] = body.message;
      return { fields };
    case AuthErrorCode.INVALID_TOKEN:
    case AuthErrorCode.TOKEN_EXPIRED:
      return { fields, form: "This link has expired or was already used. Ask for a new one." };
    case ErrorCode.RATE_LIMITED:
      return { fields, form: "Too many attempts. Wait a few seconds and try again." };
    case ErrorCode.VALIDATION_ERROR:
      for (const issue of body.issues ?? []) {
        if (has(issue.path) && !fields[issue.path]) fields[issue.path] = issue.message;
      }
      return Object.keys(fields).length ? { fields } : { fields, form: body.message };
    default:
      return { fields, form: body.message };
  }
}
