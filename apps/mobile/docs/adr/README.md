# Architecture decision records

An ADR records one decision that is costly to reverse: what was decided, why,
and what it costs. These were backfilled from decisions already written in
`docs/*.md`, `CLAUDE.md` and git history; each one cites its source. They add
no new decisions.

## When to write one

Write an ADR when a change picks one approach over a real alternative and a
future contributor would otherwise undo it by accident (a new dependency, a new
platform rule, a data-retention rule, a release rule). Do not write one for a
bug fix or a visual change.

## How

1. Copy the template below to `docs/adr/NNNN-short-title.md` with the next number.
2. Keep it to one page. Cite the doc, commit or PR that holds the evidence.
3. Add a row to the index. Never delete an ADR; mark it `Superseded by NNNN` and write the new one.

## Template

```
# NNNN. Title

Status: Proposed | Accepted | Superseded by NNNN
Source: doc, commit or PR that records the decision

## Context
What forced the decision.

## Decision
What we do.

## Consequences
What gets easier, what gets harder, what to watch.
```

## Index

| ADR | Decision | Status |
| --- | --- | --- |
| [0001](0001-native-kotlin-capture.md) | Capture and upload run in Kotlin, not Dart | Accepted |
| [0002](0002-riverpod-retry-disabled.md) | Riverpod 3 with automatic retry disabled | Accepted |
| [0003](0003-pigeon-native-bridge.md) | Pigeon for the Dart-Kotlin bridge, one file per concern | Accepted |
| [0004](0004-sideload-only-in-app-update.md) | Sideload-only distribution with in-app update | Accepted |
| [0005](0005-keystore-encrypted-outbox.md) | Keystore-encrypted outbox, text wiped on ack | Accepted |
| [0006](0006-pr-title-versioning.md) | The merged PR title decides the release version | Superseded by 0007 |
| [0007](0007-slow-readable-versions.md) | Nine builds per patch; minor and major only by label | Accepted |
