# Play Protect appeal (draft)

For the form at https://support.google.com/googleplay/android-developer/contact/protectappeals. Fill the placeholders, then paste each answer into the matching field.

## Contact

- Developer name: `<OWNER NAME>`
- Contact email: `<OWNER EMAIL>`
- Developer Console account or ID: `<DEVELOPER ID>`

## App

- Name: Trace
- Package name: `app.tracemoney.android`
- Distribution: GitHub Releases, https://github.com/TVRCloud/trace/releases (APK, not yet on Google Play)
- The package is registered in the Android Developer Console.
- Warning seen: "App blocked to protect your device" when the APK is installed from a browser, messaging app or file manager.

## Justification (paste into "Why should this app not be blocked?")

Trace is a personal finance app. Its core feature is SMS-based money management: it reads bank and UPI transaction alerts on the user's phone and logs each payment as a transaction, so the user does not type it in.

- `RECEIVE_SMS`: needed to receive new bank alerts as they arrive. No other app function or permission can do this. The app never reads old messages and never sends SMS.
- `NotificationListenerService`: needed to read payment notifications from the bank and UPI apps the user selects. The user turns on each of SMS and notification access separately, on a screen that explains why.

Data read, sent and stored:

- On the phone, before anything is stored, the app drops one-time passwords, messages from personal numbers, messages with no payment amount and notifications from apps the user did not pick.
- Only the parsed result is sent: amount, direction, merchant, last four digits of the account or card, time and sender name. The original message text is not uploaded; it stays on the phone, encrypted with a key in the Android Keystore.
- The privacy policy is public: https://app.trace-money.workers.dev/privacy `<REPLACE WITH THE LIVE URL>`.

Security:

- HTTPS only for all network traffic.
- Encrypted on-device storage for message text.
- No data is sold or shared for advertising.
- Users can delete their account and data in the app and on the web.

We ask that Trace be allowed to install, since the SMS and notification access is the declared, user-controlled core purpose of the app.
