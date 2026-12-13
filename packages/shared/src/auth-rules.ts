// Auth limits and the live password checklist, shared by the web and mobile forms. The limits match the
// server (apps/api/src/lib/auth.ts: minPasswordLength / maxPasswordLength). No zod here: the web app imports
// this eagerly; the form schemas are in schemas/auth.ts.

export const PASSWORD_MIN = 10;
export const PASSWORD_MAX = 128;
export const NAME_MAX = 80;
/** What the server stores at most (apps/api/src/lib/user-name.ts): above the form's NAME_MAX, so no form hits it. */
export const NAME_SERVER_MAX = 100;
/**
 * The shortest gap between two account emails of one kind (verify, reset) for one person. The server sends nothing
 * for a second ask inside it (apps/api/src/lib/mail/deliver.ts); the forms count it down on the button.
 */
export const RESEND_COOLDOWN_SECONDS = 60;

/** One line of the live password checklist. */
export type PasswordCheck = { id: "length" | "notTooLong" | "notEmail"; label: string; met: boolean };

/**
 * The password rules as a checklist, ticked live as the person types. Mirrors
 * the server (length) plus one sensible extra (not the email itself).
 * "notTooLong" only appears once it fails, so the list stays short.
 */
export function passwordChecks(password: string, email = ""): PasswordCheck[] {
  const checks: PasswordCheck[] = [
    { id: "length", label: `At least ${PASSWORD_MIN} characters`, met: password.length >= PASSWORD_MIN },
    {
      id: "notEmail",
      label: "Not your email address",
      met: password.length > 0 && password.trim().toLowerCase() !== email.trim().toLowerCase(),
    },
  ];
  if (password.length > PASSWORD_MAX) {
    checks.push({ id: "notTooLong", label: `At most ${PASSWORD_MAX} characters`, met: false });
  }
  return checks;
}
