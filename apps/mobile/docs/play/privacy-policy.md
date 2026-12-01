# Privacy policy

The privacy policy and the terms are published on the website, one copy for the web and the app:

- Privacy policy: https://app.trace-money.workers.dev/privacy
- Terms of use: https://app.trace-money.workers.dev/terms

Source: `apps/web/src/features/legal/` (the text) and `legal-info.ts` (date and contact). The app opens them from Settings > About and from the last sign-up step (`lib/core/legal.dart`). Put the privacy-policy URL above in the Android Developer Console and in Play Console (App content) if the app is ever listed.

Keep the policy in step with what the code does: ADR 0019 (crash reports), 0025 and 0027 (what the phone keeps and uploads). Have a lawyer read both pages before a wide launch; they are not legal advice. The contact is the GitHub issue tracker until there is a monitored email (`CONTACT_URL`).
