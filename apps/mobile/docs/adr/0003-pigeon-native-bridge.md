# 0003. Pigeon for the Dart-Kotlin bridge, one file per concern

Status: Accepted
Source: `pigeons/capture_api.dart` and `pigeons/update_api.dart` headers; root `CLAUDE.md` ("Run `dart run pigeon`"); commit `15bdc2a` (update API split).

## Context
The UI needs a typed, safe way to talk to the native pipeline without
hand-written method channels, and the API key must not leak into Dart.

## Decision
Pigeon generates both sides from `pigeons/*.dart`. Capture and update are
separate files "so the capture pipeline never depends on updates". Generated
`*.g.dart` and `*.g.kt` are committed and never edited by hand. Dart code goes
through the `CaptureNative` and `UpdateNative` seams, not the generated classes.
The haptics channel is a small hand-written channel (`HapticsChannel.kt`).

## Consequences
- A bridge change touches the Pigeon file, both generated outputs, the Dart seam and the Kotlin impl, and needs `dart run pigeon --input pigeons/<file>.dart`.
- The API surface encodes privacy rules: the key goes in once and only its last 4 characters come back; `OutboxEntry` never carries raw text.
- Widget tests use `test/helpers/fake_native.dart` instead of a platform channel.
