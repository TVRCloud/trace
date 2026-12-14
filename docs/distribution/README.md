# Distribution

Trace for Android reads bank SMS and notifications, so Google Play Protect blocks it ("App blocked to protect your device") when installed from outside a store. Developers have no exemption. Options:

1. **GitHub APK plus install guide (live).** Releases on https://github.com/TVRCloud/trace/releases; the web page `/get-app` explains the download and the Play Protect workaround. In-app updates (Settings > About > Check for updates) cover every install after the first.
2. **Play Protect appeal.** Draft in [play-protect-appeal.md](play-protect-appeal.md). Submit it, expect no guaranteed result.
3. **Developer verification, limited distribution.** Google's developer verification program has a limited-distribution path for small audiences. Check the current terms before relying on it.
4. **Other free stores to check.** Indus Appstore (India) and Samsung Galaxy Store: confirm their SMS and notification policies and fees first.
5. **Google Play, later.** Needs the SMS and call log permissions declaration (core-feature approval), a closed test and the store listing.

## Log

- 2026-12-14: Play Protect appeal submitted for `app.tracemoney.android` from amegh2002@gmail.com, with the v0.28.0 APK (SHA-256 `53a7e6d7…8bea`, VirusTotal 0/65 detections). Google sends no reply; check by installing the APK from a browser on a phone in a few days.
