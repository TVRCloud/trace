import { authClient } from "@/lib/auth-client";

/**
 * Whether an email is free for a new account (POST /api/auth/sign-up/check-email).
 * Returns undefined when the check can't answer (offline, rate limited): the
 * flow then carries on and sign-up itself reports a taken email.
 */
export async function checkEmailAvailable(email: string): Promise<boolean | undefined> {
  const { data, error } = await authClient.$fetch<{ available: boolean }>("/sign-up/check-email", {
    method: "POST",
    body: { email },
  });
  if (error || !data) return undefined;
  return data.available;
}
