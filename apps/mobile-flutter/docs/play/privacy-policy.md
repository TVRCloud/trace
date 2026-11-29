# Privacy Policy: Expense Companion

> Draft. Fill in the three `<...>` fields, host this page at a public HTTPS URL
> and put that URL in Play Console (App content > Privacy policy) and inside
> the app. Have it reviewed before publishing; it is not legal advice.

**Developer:** `<legal name or company>`
**Contact:** `<support email>`
**Effective date:** `<date>`

Expense Companion is an Android app that reads bank payment messages on your
phone and adds them to **your own** Expense Tracker server, so you do not have
to type each payment in by hand.

## What the app reads

Only if you switch each one on, and only after the screen that explains it:

| Source | What is read | When |
| --- | --- | --- |
| Incoming SMS (`RECEIVE_SMS`) | Messages from bank / payment sender IDs (or senders you add) that contain a payment amount | When a message arrives. Old messages are never read. |
| Notifications (Notification access) | Notifications from the bank and payment apps **you pick** that contain a payment amount | When a notification is posted |
| Home screen widgets (optional) | While a widget is on your home screen, the app asks your own server for the figures it shows, using your key, so it fills without opening the app | About every 30 minutes and once when a widget is added. Nothing is sent anywhere else, and nothing is requested once the last widget is removed or you disconnect. Widgets show amounts on your home screen (also while the app lock is on) unless you turn on Hide balance. |
| Alerts from your server (optional, `POST_NOTIFICATIONS`) | Your own alerts (budget limits, bill reminders, weekly review) fetched with your key and shown as notifications; the lock screen shows only "New alert" | About every 15 minutes while the switch is on. Nothing is sent anywhere else. |
| Camera (optional) | A QR code shown by your Expense Tracker web app, to connect this phone | Only while you tap "Scan QR". Nothing is saved. |

## What is filtered out on the phone

Before anything is stored, the app drops, on the spot:

- one-time passwords and verification codes,
- messages from personal numbers and contacts,
- messages that do not contain a payment amount,
- notifications from any app you did not pick.

Dropped messages are never saved or sent. The app keeps only a **count** per
reason ("5 OTPs skipped"), never the text or the sender.

## What is sent, and where

Messages that pass the filter are sent over HTTPS (TLS) to **the server address
you entered when connecting this phone**, with the API key you created in your
own Expense Tracker account. The developer does not operate that server and
does not receive your messages.

What is sent: the message text, the sender ID or bank-app name, and the time it
arrived. Your server turns it into a transaction.

The app has **no** advertising, analytics, crash-reporting or tracking
libraries and does not share data with third parties.

## What is stored on the phone

- **Pending messages**, encrypted with a key held in the Android Keystore. The
  text is erased as soon as your server confirms it. Messages the server
  rejected are erased after 7 days.
- **A status log** (amount, direction, sender name, status; no message text),
  deleted after 30 days.
- **The API key**, in Android encrypted storage. It is shown only as its last
  four characters.
- **A cached copy of your balances** to show the Home screen instantly. It is
  encrypted with a key that never leaves the phone's secure hardware store, and
  removed when you disconnect.

Backups are switched off: none of this is included in Android cloud backup or
device-to-device transfer.

## App lock

You can turn on an app lock in Settings. It uses the fingerprint, face or screen lock your phone already has, through the Android system prompt. Expense Companion never sees or stores your fingerprint or face, only whether Android accepted it.

## Your choices and deleting your data

- Turn SMS or notification capture off at any time in **Settings**; the app
  stops reading immediately.
- **Disconnect** (Settings) removes the key, stops capture, deletes unsent
  captures and clears the saved balances and search history from the phone.
- Uninstalling the app removes everything the app stored on the phone.
- Data already on your server is managed in your Expense Tracker account (web
  app): revoke the key, edit or delete transactions there.
- You can revoke the SMS permission and notification access in Android
  Settings at any time.

## Security

HTTPS only (plain HTTP is blocked), encrypted local storage, no logging of
message text or the key, and no cloud backup. See the in-repo `docs/security.md`.

## Children

The app is not directed to children under 13.

## Changes

If this policy changes, the new version will be posted at this address with a
new effective date.

## Contact

`<support email>`
