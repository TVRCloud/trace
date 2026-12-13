import { z } from "zod";

// Auth form rules, shared by the web and mobile forms. The limits match the
// server (apps/api/src/lib/auth.ts: minPasswordLength / maxPasswordLength), so
// a form never accepts what the API would reject.

import { NAME_MAX, PASSWORD_MAX, PASSWORD_MIN } from "../auth-rules";

export * from "../auth-rules";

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
