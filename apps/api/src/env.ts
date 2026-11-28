// Optional keys are in the env files but not yet in wrangler.jsonc secrets.required,
// so Wrangler doesn't load them. Make one required when its feature ships.
export type Bindings = {
  DB: D1Database;
  BETTER_AUTH_SECRET: string;
  BETTER_AUTH_URL: string;
  /** Web app origin: trusted by Better Auth and allowed by CORS. */
  WEB_ORIGIN: string;
  /** Phase 2: encrypts raw captured SMS text at rest. */
  CAPTURE_ENCRYPTION_KEY?: string;
  /** Password reset and verification email (if Resend is chosen). */
  RESEND_API_KEY?: string;
  SENTRY_DSN?: string;
  /** Phase 5: web push. */
  VAPID_PUBLIC_KEY?: string;
  VAPID_PRIVATE_KEY?: string;
  VAPID_SUBJECT?: string;
};
