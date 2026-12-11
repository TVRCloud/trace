import { z } from "zod";

// Auth form rules, shared by the web and mobile forms. The limits match the
// server (apps/api/src/lib/auth.ts: minPasswordLength / maxPasswordLength), so
// a form never accepts what the API would reject.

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

const email = z.string().trim().min(1, "Enter your email.").email("Enter a valid email, like name@example.com.");

export const signInSchema = z.object({
  email,
  password: z.string().min(1, "Enter your password."),
});

export const signUpSchema = z.object({
  name: z.string().trim().min(1, "Enter your name.").max(NAME_MAX, `Keep it under ${NAME_MAX} characters.`),
  email,
  password: z
    .string()
    .min(PASSWORD_MIN, `Use at least ${PASSWORD_MIN} characters.`)
    .max(PASSWORD_MAX, `Use at most ${PASSWORD_MAX} characters.`),
}).refine((v) => v.password.trim().toLowerCase() !== v.email.trim().toLowerCase(), {
  path: ["password"],
  message: "Choose something other than your email address.",
});

/** Forgot password: just the email the reset link goes to. */
export const forgotPasswordSchema = z.object({ email });

/** Reset password: the same length rules as sign-up, typed twice. */
export const resetPasswordSchema = z
  .object({
    password: z
      .string()
      .min(PASSWORD_MIN, `Use at least ${PASSWORD_MIN} characters.`)
      .max(PASSWORD_MAX, `Use at most ${PASSWORD_MAX} characters.`),
    confirm: z.string().min(1, "Type the new password again."),
  })
  .refine((v) => v.password === v.confirm, { path: ["confirm"], message: "The two passwords don't match." });

export type SignInInput = z.infer<typeof signInSchema>;
export type ForgotPasswordInput = z.infer<typeof forgotPasswordSchema>;
export type ResetPasswordInput = z.infer<typeof resetPasswordSchema>;
export type SignUpInput = z.infer<typeof signUpSchema>;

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
