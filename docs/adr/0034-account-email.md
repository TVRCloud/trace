# 0034. Account email: password reset and verification over Gmail SMTP

- Status: Accepted
- Date: 2026-12-11

## Context

People who forget their password had no way back in, and Trace never checked that an email address belongs to the person who typed it. Both need email. Constraints: free tiers only, no domain yet (so no Resend or Cloudflare Email sending from our own domain), Workers Free's 10 ms CPU per request, and no user enumeration (sign-in already answers the same for unknown emails).

## Decision

**Transport: Gmail over SMTP, owner-approved.** A Gmail account with 2-Step Verification and an app password, reached from the Worker over TCP sockets (`cloudflare:sockets`). Library: [`worker-mailer`](https://github.com/zou-yu/worker-mailer) 1.3.1, pinned exactly (MIT, no dependencies, npm provenance, about 100k downloads a week, published 2026-11-03). It speaks EHLO, STARTTLS, AUTH PLAIN/LOGIN, MAIL, RCPT, DATA over `connect()`.

- **Port 465 with TLS from the first byte**, not 587 with STARTTLS. worker-mailer carries on in plain text when a server doesn't advertise STARTTLS, so anyone in the path who strips that line would read the app password. Implicit TLS has no such downgrade.
- The library is imported on first send (`await import`), so normal requests never load it, and its own logging is off (server replies can quote the recipient).
- **One small interface.** `sendMail(env, { to, subject, text, html })` and `mailConfigured(env)` in `apps/api/src/lib/mail/transport.ts` are the only code that knows about Gmail. When a domain and an HTTP provider (Resend, Cloudflare Email) arrive, rewrite that file and the env keys; templates, caps, logging and auth config stay as they are.
- Env: `GMAIL_USER`, `GMAIL_APP_PASSWORD`, optional `MAIL_FROM_NAME` (default "Trace"); `RESEND_API_KEY` is gone. Optional, not in `secrets.required`: unset means `mail.not_configured` is logged and nothing is sent, while every endpoint answers exactly as it would with mail on, so deploys work before the owner adds the secrets.

**Sending.** Better Auth's `sendResetPassword` and `sendVerificationEmail` hand the message to `queueMail`, which runs it under the request's `waitUntil` (kept in the request context) and returns at once. The response time doesn't depend on whether an email went out, which also keeps timing from telling known and unknown addresses apart. Logs carry `mail.sent`, `mail.failed` (with an address-free `errorClass`: timeout, auth, connect, rejected, other) or `mail.capped`, and the kind (`reset` or `verify`) only: never the address, link or token. A failure is also reported to Sentry as a new error carrying the class only.

**Password reset.** `emailAndPassword.sendResetPassword`, token valid 1 hour and once, `revokeSessionsOnPasswordReset: true`. The email links to the web page `<BETTER_AUTH_URL>/reset-password?token=...` (not Better Auth's redirect route), which posts the token and new password to `/api/auth/reset-password`. Unknown emails get the same 200 body and nothing is sent (Better Auth).

**Email verification: soft.** `sendOnSignUp: true`, `autoSignInAfterVerification: false`, `requireEmailVerification: false` (nobody is locked out), link valid 24 hours. The link is `<BETTER_AUTH_URL>/api/auth/verify-email?token=...&callbackURL=/verify-email`; Better Auth marks the email verified (without signing anyone in: an automatic sign-in would let someone who signed up with another person's address and their own password pull the address owner into that account, a login CSRF) and redirects to the web `/verify-email` page, with `?error=TOKEN_EXPIRED` or `INVALID_TOKEN` when it can't. A signed-in, unverified person sees a quiet card in Settings with **Resend email**; resending once verified answers 400 `EMAIL_ALREADY_VERIFIED` ("Email is already verified"), which the Android app reads as verified. Migration 0016 marks every existing account verified (the owner trusts them).

**Limits.** Better Auth `customRules` (D1-backed): `/request-password-reset` and `/send-verification-email` 3 per 15 minutes per IP. On top, 3 emails per 15 minutes per person and kind (`mail:<kind>:<user id>` in `rate_limit`), so one inbox can't be flooded from many IPs. The window is 15 minutes because Better Auth prunes `rate_limit` rows older than its longest rule. Gmail itself allows about 500 a day, far above Trace's need.

## Consequences

- Reset and verification work with no paid service and no domain. Mail comes from a Gmail address, which looks less official and may land in spam more often than a domain sender; the emails are plain (no images, no tracking) to help.
- Losing or revoking the app password stops all mail quietly for users: watch for `mail.failed` with `errorClass: "auth"`.
- Swapping to an HTTP provider later touches `lib/mail/transport.ts`, `env.ts` and docs/environment.md only.
- Verification is informational today. Making it required later is a config switch plus a sign-in state in both apps.

## Amendment (2026-12-11): day cap, sign-up limit and a send deadline

- **One cap for all of Trace per UTC day:** 400 verify and reset mails together (Gmail allows about 500). Verify mails stop at 300, so 100 stay for password resets, which get someone back into their account. One counter in `rate_limit` (`mail:day:<YYYY-MM-DD>`), taken in one upsert that only counts while under the caller's maximum (`takeDailySlot`), after the per-person cap. A stopped mail logs `mail.capped` with `kind` and `scope` (`person` or `day`).
- **Sign-up: 5 an hour per IP** (Better Auth's default is 3 per 10 seconds), since every sign-up sends a verification mail. Better Auth deletes `rate_limit` rows older than its longest rule window, which is now this hour, so the 15-minute rules and the API's one-minute windows keep working (proven on a real D1); the day counter dates its row at the end of its day, so pruning cannot reset it early.
- **One send gives up after 20 seconds** (on top of the transport's 10-second socket timeouts), logged as `mail.failed` with `errorClass: "timeout"` and `outcome: "unknown"` (other failures say `outcome: "not_sent"`), so a stuck SMTP exchange never holds the Worker. A timeout is an unknown outcome: Gmail may have taken the message just before the deadline. Nothing retries a send, so the only duplicate is the person asking again and getting two mails, which is harmless (the newest link works; a reset link works once).
- **Names:** Better Auth stores any length, so sign-up and profile edits refuse a name over 100 characters (400 `VALIDATION_ERROR` on `name`; the forms stop at 80).
- **Account delete** also removes the person's `rate_limit` counters (keys with their user id) and `verification` rows (value = their id, or identifier = their email), which have no foreign key to cascade from.
