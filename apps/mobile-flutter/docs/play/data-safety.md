# Play Console: Data safety form answers

Answers for **App content > Data safety**, matched to what the code actually
does (re-check after any feature change; Google compares this form to the app).

## Overview questions

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | Yes |
| Is all of the user data collected by your app encrypted in transit? | Yes (HTTPS only; `usesCleartextTraffic=false`, network security config blocks HTTP) |
| Do you provide a way for users to request that their data be deleted? | Yes (see below) |

## Data types

"Collected" = leaves the phone. Messages go only to the server address the user
typed in, not to the developer. If you operate that server yourself for users,
keep these answers as "collected"; do not tick "not collected".

| Category / type | Collected | Shared | Purpose | Optional | Notes |
| --- | --- | --- | --- | --- | --- |
| Messages > SMS or MMS | Yes | No | App functionality | Yes (feature is opt-in) | Only bank/payment messages that pass the on-device filter; OTPs and personal messages are dropped on the phone |
| Financial info > Other financial info | Yes | No | App functionality | Yes | Payment amounts, merchants and account digits inside those messages |
| App activity / Device or other IDs / Location / Contacts / Photos / Audio / Web history | No | | | | |
| Personal info (name, email) | No | | | | The server may show the user's own name from their account; the app does not collect it |
| App info and performance (crash logs, diagnostics) | No | | | | No analytics or crash SDK |

"Shared" is **No** for everything: data goes to the user's own server, acting as
the user's service provider, and is not transferred to third parties for their
own use. If Google's reviewer asks, explain that the server is user-hosted.

## Security practices

| Question | Answer |
| --- | --- |
| Data encrypted in transit | Yes |
| Users can request data deletion | Yes: in-app **Disconnect** clears local data; server data is deleted in the web app / by revoking the key. Add the same instructions at your privacy-policy URL, plus a support email, to satisfy the "deletion request" URL field |
| Committed to the Play Families Policy | No (not for children) |
| Independent security review | No (unless you commission one) |

## Biometrics

The optional app lock uses the Android system biometric prompt. The app receives only a success or failure result, never biometric data, so nothing is declared under "Health and fitness / Personal info" for it.

## In-app disclosure (required for SMS / notification access)

Google requires a prominent in-app disclosure **before** the permission
request. The existing rationale screens (`lib/features/settings/rationale_screen.dart`)
must keep saying, in plain words:

1. which data is read (bank SMS / notifications from picked apps),
2. that it is sent to the user's server,
3. that OTPs and personal messages are never read or sent,
4. a button that is the only way to continue (it is not labelled "Allow").
