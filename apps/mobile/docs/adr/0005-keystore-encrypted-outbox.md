# 0005. Keystore-encrypted outbox, text wiped on ack

Status: Accepted
Source: `docs/architecture.md` ("Outbox and privacy"), `docs/security.md` (controls table); commits `b067c52`, `a4862f4` (PR #30, wipe unsent captures on disconnect).

## Context
Captured bank messages are sensitive but must survive offline periods, reboots
and server outages until the backend acknowledges them.

## Decision
Message text is stored in a Room outbox, encrypted with AES-256-GCM using a
non-exportable Android Keystore key. The text is erased when the server acks the
row or the row is merged into an SMS; failed rows lose their text after 7 days;
log rows (sender, amount preview, outcome) are pruned after 30 days. The server
URL and API key live in EncryptedSharedPreferences. Backups and device transfer
are disabled. Disconnecting, or switching to a different server, deletes unsent
captures.

## Consequences
- Reinstalling after uninstall loses the keys and the outbox, by design.
- Anything dropped by `CaptureFilter` is never written anywhere; skips are counted by reason only.
- Logs must never contain message text, sender or key.
- Tests use an in-memory store and a fake cipher; keep `OutboxRepository` free of Android types.
