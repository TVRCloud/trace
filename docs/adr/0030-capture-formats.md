# 0030. Log the format of messages no parser could use

- Status: Accepted
- Date: 2026-12-10
- Amends: [0025](0025-sms-capture-and-review.md), [0027](0027-messages-kept-on-the-phone.md)

## Context

ADR 0025 sends parsed fields only and ADR 0027 keeps the text on the phone. That protects people, but it leaves the owner blind: a message the parsers cannot read goes to Review, and nothing on the server says why or what such messages look like, so the parsers cannot be improved from real traffic. The reason is known on the server; the shape of the message is not.

## Decision

For a capture that ends up queued for Review, the phone may also send `format`: a masked template of the message, 400 characters at most.

- **What is sent:** the message with every digit run replaced by `9` and every amount such as `Rs 1,234.50` replaced by `{amt}`. Letters and words stay, so "Rs {amt} debited from A/c XX9 on 9-9-9" is a format. **Never the raw text.** The phone does the masking; the contract is in the `format` comment of `captureItemSchema` (`packages/shared/src/captures.ts`).
- **The server does not trust the phone.** `sanitizeFormat` (`apps/api/src/modules/captures/capture-format.ts`) masks again: emails, UPI ids, links and phone-like numbers become `{email}`, `{upi}`, `{url}`, `{phone}`, every other digit run becomes `9`, whitespace collapses, 400 characters at most. The result is stable: masking it again changes nothing.
- **Where it goes:** one row in the new table `capture_formats` (migration 0011) per distinct `sender|format`, counted: `id` (SHA-256 hex of `sender|format`), `sender` (the bank's sender id, or the app package), `channel`, `parser_id`, `parser_version`, `reason`, `format`, `count`, `first_seen_at`, `last_seen_at`. **There is no `user_id`**: the row cannot be traced to a person, and by design it survives account deletion (ADR 0031). A capture that created a transaction sends and stores nothing.
- **The server is the trust boundary.** It masks again: emails, UPI ids, links and phone numbers become placeholders, every digit run becomes `9`, and **every word outside a fixed bank-message vocabulary becomes `{w}`** (runs merge), so a person's or shop's name, or a note, never reaches the table. The sender is kept only when it looks like a bank sender id (`VM-HDFCBK`) or an app package name; anything else (a phone number, a name) is stored as `{other}`.
- **A log line** `capture.unmatched` with `{ reason, sender, parserId, parserVersion }` is written per queued capture that has a format: no user id, no amount, and not the outline itself.
- **Retention:** no expiry; the table stops taking new formats at 5000 rows (known formats still count), so it stays small on the D1 free tier. Delete rows by hand once a parser handles them.
- **How to read it:** `pnpm --filter @trace/api wrangler d1 execute DB --remote --command "select reason,sender,format,count from capture_formats order by count desc limit 50"`.
- **Privacy policy** says so (updated 10 December 2026): an anonymous outline of messages we could not read is sent and kept, unlinked to the person.
- Failures are best effort: the person's captures are saved first; if recording a format fails it is logged (`capture.format_failed`) and the sync still succeeds.

## Consequences

- Parsers can be improved from what real messages look like, ranked by how often they fail.
- This is a change to "the text never leaves the phone". The text still does not, but a masked outline does. A template can still carry a merchant name or a rare word, which is why masking is double and best effort, and why the policy states it plainly.
- Existing users should be told (a separate item: the apps do not yet show a policy-changed notice).
- Old app versions send no `format`; nothing breaks, they are just not logged.
- Because the id is a hash of `sender|format`, one popular format is one row however many people send it.
