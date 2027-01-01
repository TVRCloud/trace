# Architecture

## Why native capture

Background SMS and notification delivery must work while the Flutter UI is
dead. Spinning up a Dart engine inside a BroadcastReceiver is fragile under
OEM battery killers, so everything from "message arrives" to "server acked"
is Kotlin. Flutter is only the UI.

```
SMS_RECEIVED ──> SmsReceiver ──┐
                               ├─> CaptureFilter ──(drop: never stored)
Notification ──> BankNotif.. ──┘        │ accept
                                        v
                           OutboxRepository (Room, text AES-GCM/Keystore)
                              SMS: READY         notification: HELD 5 min
                              SMS matching a HELD notification -> notification MERGED_INTO_SMS,
                              SMS gets alsoSeenIn=["notification"]
                                        │
                           UploadWorker (WorkManager, network constraint)
                              UploadRunner: oldest first, one request at a time
                              POST /api/captures/sync (50 a batch), item id = row UUID
                                        │
                  2xx ack: ACKED, text wiped (kept on the phone only if the server queued it for Review, or no parser
                           format matched it: see "Outbox and privacy"), server status kept for the log
                  401: stop, reconnectNeeded = true (rows kept)
                  403/408/429/5xx/network: retry; whole queue waits max(backoff, Retry-After)
                  other 4xx: FAILED, not retried (text wiped after 7 days)
                                        │
                  run Done and PARSER_VERSION > stored re-read version:
                           RereadRunner: kept Review texts (queued, capture id) parsed again,
                           POST /api/captures/reread (50 a batch); created wipes the text, queued updates the reason;
                           version stored only when every batch got a 200; 401 stops, else retry with backoff
```

## CaptureFilter (on device)

1. OTP / one-time password / verification code: dropped. Fraud-warning
   boilerplate inside a real payment alert ("Never share OTP, PIN or CVV")
   is stripped before this check, so such alerts pass; a message that still
   names an OTP afterwards is dropped.
2. SMS sender must be a known bank / payment header (also bare, e.g.
   `HDFCBK`) or on the user allowlist (entry matches the whole sender or its
   header part). A header that only has the DLT shape
   (`^[A-Z]{2}-[A-Z0-9]{3,9}(-[A-Z])?$`, e.g. `VM-LOANAPP`) passes only when
   the person turns on Settings > Extra SMS senders > "Accept any bank-style
   sender" (off by default: a header is trivial to spoof). Personal
   numbers never pass. Notification package must be on the user-picked
   bank-app list.
3. Money: a transaction verb (debited, credited, debit, credit, spent, paid,
   UPI, NEFT, IMPS, autopay, EMI, charged, reversed, cashback, ...) plus a
   currency amount (`Rs|INR|Rupees|₹`, common foreign codes, `$ € £`,
   `Amt`/`Amount`) or a verb followed by a bare amount ("debited 250.00").

Notification text is built from title, expanded text, text, sub text, text
lines and messaging-style entries (`NotificationText`). A group summary is
kept only when it carries a payment.

Skipped messages are counted by reason (OTP, not a payment, other sender) in
`CaptureSettings`; counts only, no text or sender. Activity > Captures shows
them.

A dropped message (filtered out above) is never written anywhere. A message that passes the filter but that no parser format matches is kept in the on-device unmatched log (below).

## Outbox and privacy

- `rawText` is AES-256-GCM encrypted with a non-exportable Android Keystore
  key (`KeystoreTextCipher`). It is wiped when the server acks the row or
  the row is merged. What stays is a status log: sender, amount preview,
  direction, local/server outcome, times. Log rows are pruned after 30 days.
  Two exceptions keep the text, encrypted and on the phone only (ADR 0027):
  - **Review preview:** a row the server queued for Review keeps its text until the person resolves, confirms or
    discards the item (`forgetMessage`), 30 days at most. Review reads it with `messageText(captureId)`; the
    server's capture id is the outbox row id.
  - **Unmatched log:** a row no parser format matched (`unmatched = 1`) keeps its text for 90 days, at most 200
    rows. Settings > Unmatched messages lists them; Share sends a masked copy (`lib/core/mask_message.dart`:
    balances, long numbers, masked-account digits and codes hidden). Nothing uploads by itself. Clear empties it.
  Disconnect wipes everything.
- API key + server URL live in EncryptedSharedPreferences (Keystore master
  key). Dart only ever reads the last 4 characters and the host; review API
  calls get a per-request `Authorization` header via `authHeader()`.
- HTTPS only: `usesCleartextTraffic=false` + `network_security_config`.
  The debug build type overrides the config to allow cleartext to
  `10.0.2.2` only (emulator -> host backend).
- `allowBackup=false` and data-extraction rules exclude everything.

## Notification hold (device) vs server hold

The device holds a notification 5 minutes. If a matching SMS (same amount,
same direction, last4 equal or missing on one side) lands inside the hold,
only the SMS is uploaded. The server then holds any notification it does
receive for 15 minutes (`pending` / `waiting_for_sms`) and applies the SMS
source-of-truth rules.

## Flutter side

- Riverpod 3 (automatic retry disabled so 401/429 are never hammered),
  go_router with a `StatefulShellRoute` for Home / Activity / Review / Settings.
- `ReviewApi` (dio): envelope unwrap + error mapping (`ApiException`), an
  `Idempotency-Key` on every mutation. One key per user action and body, so
  retrying the same action is applied once.
- Home is one request: `GET /api/integrations/home` (accounts, month stats,
  latest 3, review counts), parsed into `HomeData` (`lib/core/home.dart`).
  Older servers without it (404) get the same map from summary +
  transactions + review. The last response is kept on the device
  (shared_preferences, app-private; cleared on disconnect or a new key) and
  shown on the first frame, then refreshed in the background; a failed
  refresh keeps the cached copy. The tab badge reads these counts, not the
  full review inbox.
- The auth header is read from encrypted native storage once and kept in
  `NativeAuth`; connecting or disconnecting rebuilds it.
- Local log refresh: Kotlin pushes `onOutboxChanged` via a Pigeon FlutterApi
  when an engine is attached; the app also refreshes on resume.
- Signature element: a capture-log row animates in (ease-out, no overshoot,
  brief amber highlight) only on the transition to "acked"; never on first
  paint and never when `MediaQuery.disableAnimations` is on.

## Outcome chips

| Local status / server status | Chip |
|---|---|
| held | Waiting for SMS |
| ready | Waiting for network |
| merged_into_sms | Merged into SMS |
| failed | Not sent |
| created | Added |
| updated | Updated from SMS |
| queued + low_confidence / possible_duplicate / source_conflict | Needs review |
| queued + unparsed / no_matching_account / no_matching_loan | Needs an account |
| pending (waiting_for_sms) | Waiting for SMS |
| duplicate | Duplicate |
| ignored | Ignored |

## Design

Palette is the app's own (`lib/theme/tokens.dart`: charcoal/silver primary,
gold `amber` / `hero`, WCAG-tuned income/expense). Behaviour follows Apple's
HIG and the principles in the apple-design review (restraint, honest status,
one primary action per screen):

- **Tab roots** (Home, Activity, Review, Settings) use `LargeTitleScaffold`
  (`lib/shared/large_title_scaffold.dart`): a 34pt left-aligned title that
  scrolls away while a compact title fades into a translucent blurred bar.
  The bar is clear at rest and gains its material and hairline only once
  content scrolls under it. Pushed screens keep the centred inline title
  with a round back/close button.
- **Rows**: `ListRow` + `RowIcon` (`lib/shared/widgets.dart`) are the one row
  primitive for settings, pickers, forms and facts: solid colour icon square
  (`RowColors`), one-line title, value / control / chevron on the right,
  fixed 52dp height (the value drops under the title at large text).
  `warn` puts an amber glyph on the value or subtitle, so a channel that is
  on but not allowed says "Needs permission" instead of showing a plain
  green switch. `GroupedSection` indents dividers to where row text starts.
  Ledger, capture-log and review lists group rows per day.
- **Sheets** (`lib/shared/sheets.dart`): grabber and medium detent, opened on
  the root navigator above the tab bar. `SheetHeader` puts Cancel left and
  the confirming action right; `PinnedActions` keeps the primary button at
  the bottom in thumb reach and above the keyboard. `guardDiscard` +
  `SheetDiscardGuard.setDirty` make swipe-down, scrim tap and back ask
  "Discard changes?" while a form has edits.
- **Destructive actions** sit in their own group as red text.
  `confirmDestructive` (adaptive dialog) is only for what cannot be undone;
  anything reversible uses an Undo snackbar instead (sender removal; swipe
  to confirm, whose server call waits until the snackbar closes, so Undo
  needs no server-side undo).
- The tab bar and round nav buttons are the only "liquid glass" surfaces
  (`lib/shared/liquid_glass.dart`; opaque under high contrast). Content is
  always solid. Tab labels are not drawn, so each tab has a tooltip and a
  semantics label.

Typography builds hierarchy from weight + size + leading together: heavy
weights only for large titles and money, regular body text, tighter leading
and negative tracking as size grows.

Motion lives in `lib/shared/motion.dart` and collapses to instant changes
under the system "remove animations" setting. Tap-driven changes (press
release, segmented thumb, tab icons, badges) settle with no overshoot
(`Motion.settle`); the tab lens spring is critically damped. Overshoot
(`Motion.spring`) is reserved for motion after a gesture with momentum.
Haptics (`lib/shared/haptics.dart`) mark causes: selection ticks, one
impact when a swipe crosses its commit point, success on completion, a
warning on the confirming tap of a destructive action.

Inter (InterDisplay for titles and figures) throughout with tabular figures for amounts (JetBrains
Mono only for raw message text). Screens are tested at 200% text; amounts
carry sign + TalkBack labels ("Spent, 250 rupees, Swiggy"); source banners
use icon + text.
