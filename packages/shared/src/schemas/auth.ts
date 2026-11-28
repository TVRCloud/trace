import { z } from "zod";

// Auth form rules, shared by the web and mobile forms. The limits match the
// server (apps/api/src/lib/auth.ts: minPasswordLength / maxPasswordLength), so
// a form never accepts what the API would reject.

export const PASSWORD_MIN = 10;
export const PASSWORD_MAX = 128;
export const NAME_MAX = 80;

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
});

export type SignInInput = z.infer<typeof signInSchema>;
export type SignUpInput = z.infer<typeof signUpSchema>;
