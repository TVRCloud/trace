# 0027. Messages kept on the phone: Review preview and unmatched log

- Status: Accepted (amended by [0030](0030-capture-formats.md): a masked message format is logged for messages that go to Review; amended 2026-12-11: re-reading kept messages with a newer parser)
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

## Amendment (2026-12-11): re-reading kept messages

A better parser (version 7 reads HDFC card UPI spends) helps only new messages: items already in Review keep the old parser's read, and the server never has their text. The phone still has it, encrypted, for pending items. So after an app update the phone parses that kept text again and sends only the new parse to `POST /api/captures/reread` (`{ items: [{ captureId, parserVersion, parse }] }`, 1 to 50, each capture once; same per-person limit as capture sync). The text still never leaves the phone.

The server takes a read only when the capture is the caller's, still `pending`, stored by an older parser version, and the new read is better: it finds the amount and type the stored read lacked, or it is more confident without losing them. Then it lays the new read over the stored one (each parsed field takes the new value when the new read found one, else keeps the stored value, so a better read never wipes digits or a merchant the old one found) and saves it (not `local_date`, which the phone set at sync and the re-read does not resend) and runs the same decision as sync on the merged read: a confident match books the transaction and resolves the capture; otherwise the capture keeps waiting with the new reason. Everything else is `skipped` and nothing changes; a missing capture and another person's look the same. Each booking is guarded in the write batch (the capture's UPDATE only matches while it is still pending and not yet re-read by that version, then `GUARD_MISSED`), so a capture resolved or discarded since the read never gets a transaction; on a miss the server reads the captures again and plans once more (at most three tries). One read query and one write batch in the usual case. Re-reads record no `capture_formats` row (there is no outline) and log one anonymous `capture.reread` line with counts only.

## Amendment (2026-12-16): booked messages kept too

The server books a confident payment straight away (ack `created`) and it still waits in Review under "Needs review", where its sheet shows the message. The first build wiped the text for every `created` ack, so that sheet said the message was not on the phone any more. Now the phone also keeps the encrypted text of a message the server booked straight away, and of a re-read that booked it, with the same limit and the same wipe: `forgetMessage` when the person confirms, removes or discards the item (the sheet, a swipe, Confirm all), and 30 days at most (`messageText` reads older text as gone and the prune deletes the row). A confirm made from Activity or on the web cannot name the capture, so the 30-day limit is what wipes those. Duplicate, ignored and failed messages are still wiped. Disconnect and sign-out still remove everything. No schema change.
