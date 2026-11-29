# Onboarding
Purpose: three-page welcome tour shown once before sign-in.

## Files
- onboarding_screen.dart: the tour pages and their animated visuals; skippable and swipeable. Graphite look: warm ember light (`hero`) from the top that drifts with the swipe and cool slate light from below (`glowSlate`), left-set Bricolage titles, the primary `FilledButton` (off-white in dark, black in light); page one writes the captured payment onto a `HeroCard` (the tour's one hero card), page two's lock sits on a graphite tile with ember rings (`glowEmber`). `_tour()` builds the pages from `platformCapabilitiesProvider`: a phone with no capture (iOS) has two pages, without the bank alert page, and the privacy page talks about the key and the server instead of OTPs and bank senders.
- onboarding_store.dart: `loadOnboardingDone` / save of the "tour seen" flag.

## Talks to
- Providers: `onboardingDoneProvider` (`lib/core/providers.dart`). Route `/welcome` (`lib/router.dart`). No web API.

## Rules and gotchas
- Any storage failure counts as "seen"; a returning user is never walled behind the tour.
- `main()` treats an already connected phone as having seen the tour.
- Loop animations hold their final frame under "remove animations".

## Tests
- `test/onboarding_test.dart` (the capture page shows only where capture exists, no OTP wording without it; the visuals overflow under the test font, so layout is checked on rendered screens, not here).

## Last changed
Ticket 196 (Graphite colours on the hero card);
Ticket 194 (Ledger restyle: lamplight, left-set titles, the payment on a hero card, no brand gradient);
Ticket 173 (the tour is worded for phones with no capture); PR #11 (Apple-style refresh).
