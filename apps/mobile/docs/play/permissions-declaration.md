# Play Console: sensitive permissions

## 1. `RECEIVE_SMS` (restricted permission)

Google Play only allows SMS permissions for the default SMS handler or a short
list of approved exceptions, and every other use must pass the **Permissions
Declaration Form**. **Approval is not guaranteed.** An expense tracker that
reads bank SMS is the kind of app reviewers scrutinise, so decide early whether
you can ship without it (see "If the declaration is rejected").

What this app does that supports the request:

- `RECEIVE_SMS` only (no `READ_SMS`, no `SEND_SMS`), so it never reads the
  inbox or old messages, and it cannot send.
- The permission is requested at runtime only after a disclosure screen, and the
  receiver is **disabled in the manifest** until the user switches SMS capture
  on.
- Messages from personal numbers, OTPs and non-payment messages are dropped
  before storage (`CaptureFilter`).

Draft text for the form's **core functionality** box:

> The core function of Expense Companion is automatic expense tracking. When a
> bank or payment SMS arrives (sender IDs such as VM-HDFCBK), the app reads that
> single incoming message to extract a payment, and uploads it to the user's own
> Expense Tracker account so the transaction appears without manual entry.
> Without receiving the SMS the app cannot offer this function. The app uses
> RECEIVE_SMS only: it does not read the SMS inbox, and it does not send SMS.
> OTPs, messages from personal contacts and non-payment messages are discarded
> on the device before anything is stored or sent. The user turns the feature on
> explicitly, after an in-app disclosure, and can turn it off or revoke the
> permission at any time.

Prepare for review: a short screen recording showing the disclosure screen, the
permission prompt, a bank SMS being captured, and the Settings switch turning it
off; and a test account.

## 2. Notification access (`BIND_NOTIFICATION_LISTENER_SERVICE`)

Not a restricted permission, but it is sensitive: declare it in the review notes
and keep the disclosure screen. The listener is disabled until the user turns
the feature on, reads only the apps the user picked, and drops OTPs.

## 3. Removed / not requested

- `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` was removed: Play limits it to specific
  app types. The battery screen now opens the system battery list instead.
- `QUERY_ALL_PACKAGES` is not used; the bank-app picker queries launcher apps
  through a `<queries>` entry only.
- `CAMERA` is requested only when the user taps **Scan QR**.
- `USE_BIOMETRIC` (and the legacy `USE_FINGERPRINT`, merged from the `local_auth` library) are normal permissions with no runtime prompt. They let the optional app lock show the system fingerprint / face / screen-lock prompt. The app never receives biometric data, only a yes or no from Android.

## 4. In-app updates cannot go to Play

The sideloaded build declares `REQUEST_INSTALL_PACKAGES` so it can install its own updates (`docs/updates.md`). Google Play does not allow that for this kind of app, so a Play build would have to remove the permission, the `InstallResultReceiver` and the update screens first.

## If the declaration is rejected

Options, from least to most change:

1. Ship a **notification-only** build to Play (no `RECEIVE_SMS`) and keep SMS in
   the sideloaded build. Capture quality is lower (no bank SMS) but it is not a
   restricted permission.
2. Keep distributing the APK privately (the current model, `docs/release.md`).
