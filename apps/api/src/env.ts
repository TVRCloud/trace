import type { D1Database } from "@cloudflare/workers-types";

// Types are imported, not global, so web and mobile can type-check this file
// through @trace/api-client without Cloudflare's global types.
//
// Optional keys are in the env files but not yet in wrangler.jsonc secrets.required,
// so Wrangler doesn't load them locally. Make one required when its feature ships.
export type Bindings = {
  DB: D1Database;
  BETTER_AUTH_SECRET: string;
  /** Origin users open in the browser: the `app` Worker, which forwards /api here. */
  BETTER_AUTH_URL: string;
  /** Phase 2: encrypts raw captured SMS text at rest. */
  CAPTURE_ENCRYPTION_KEY?: string;
  /**
   * Password reset and verification email (ADR 0034): the Gmail address mail is sent
   * from, and its 16-character app password. Unset: nothing is sent (mail.not_configured).
   */
  GMAIL_USER?: string;
  GMAIL_APP_PASSWORD?: string;
  /** Sender name shown in the inbox. Default "Trace". */
  MAIL_FROM_NAME?: string;
  SENTRY_DSN?: string;
  /** Phase 5: web push. */
  VAPID_PUBLIC_KEY?: string;
  VAPID_PRIVATE_KEY?: string;
  VAPID_SUBJECT?: string;
};
