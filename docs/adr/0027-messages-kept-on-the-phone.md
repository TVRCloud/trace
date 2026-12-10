# 0027. Messages kept on the phone: Review preview and unmatched log

- Status: Accepted (amended by [0030](0030-capture-formats.md): a masked message format is logged for messages that go to Review)
- Date: 2026-11-30

## Context

ADR 0025 keeps the raw bank message off the server and says the phone keeps it encrypted for 30 days so Review can show it. The first build wiped the text as soon as the server acknowledged a message, so Review showed only parsed fields and the owner could not see what a message said before filing it. Messages no parser format matched left no trace at all, so there was nothing to learn from when improving the parser. Issue #33.

## Decision

- **Review preview.** A message the server queued for Review keeps its encrypted text on the phone until the person resolves, confirms, removes or discards the item (`forgetMessage`), 30 days at most. The two Review sheets read it through the new Pigeon call `messageText(captureId)`. The server's capture id is the phone's outbox row id, so no extra mapping is stored.
- **Unmatched log.** A message the parser found no format for, and that the server queued for Review, is flagged `unmatched` and keeps its text in the same encrypted outbox for 90 days, at most 200 rows. Settings > Unmatched messages lists them. Share sends a copy with balances, long numbers (references, phone and account numbers), the digits after a masked account and one-time codes hidden. Clear empties it. Nothing is uploaded automatically.
- Storage: Room database version 2 adds the `unmatched` column (`MIGRATION_1_2`); nothing is destroyed on upgrade.
- Disconnect and sign-out wipe it with the rest of the outbox.
- Retention is also enforced when reading (`messageText` and the log ignore anything past its limit) and the log screen prunes first, because the upload worker, which normally prunes, may not run.

## Consequences

- The "your messages stay on your phone" promise holds: the text never reaches the server.
- The text is lost on a reinstall, cleared app data or a new phone, and the web cannot show it. The Review sheet says so.
- The phone holds more sensitive text than before, for longer. It is encrypted with the Keystore key, excluded from backups, and bounded by the retention rules above.
- If the wipe after resolving fails (the native call errors), the text stays until the 30-day limit. Masking is best effort (patterns, not understanding): the owner reads a shared copy before sending it.
