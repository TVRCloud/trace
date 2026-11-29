# 0001. Capture and upload run in Kotlin, not Dart

Status: Accepted
Source: `docs/architecture.md` ("Why native capture"); present since the initial commit `6590106`.

## Context
Bank SMS and notifications must be captured while the Flutter UI is dead.
Starting a Dart engine inside a BroadcastReceiver is fragile under OEM battery
killers.

## Decision
Everything from "message arrives" to "server acked" is Kotlin: receivers,
`CaptureFilter`, the Room outbox, a WorkManager upload worker. Flutter is only
the UI and reads status through Pigeon.

## Consequences
- Capture works with the app swiped away, after reboot, and in Doze (QA rows 1 to 3).
- Capture rules are unit-tested on the JVM (`CaptureFilterTest`, `OutboxMergeTest`, `UploadPolicyTest`); rules in `OutboxRepository` and `UploadPolicy` stay free of Android types for that reason.
- Filter, matching and policy logic is not shared with Dart; the UI must not re-implement it.
- The backend is the real parser; the device parse (`DeviceMatcher`) is only a preview and merge heuristic.
- Details: `android/.../capture/CLAUDE.md`.
