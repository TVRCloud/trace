# Auth
Purpose: sign-in and sign-up screens (email and password, Better Auth) in two looks, and the pieces they share.

## Files
- auth_screen.dart: `AuthScreen(initialMode, again)`: switches sign-in and sign-up in place (one shared email controller). Reads `authLookProvider` once when it opens, so a new look applies the next time. `dark` forces the dark theme; `sheet` follows the system. `again` (route `?again=1`) is for a signed-in phone whose session was rejected: back button, goes Home after.
- auth_layout.dart: the frame of each look. dark: `AuthBackdrop`, scrolling form, actions pinned above the keyboard. sheet: `AuthVisual` on top (shrinks to fit), a bottom-attached squircle card with a grab handle holding the form and actions.
- auth_backdrop.dart: always dark: graphite gradient (`AppFixed.graphite` to `nearBlack`), ember and slate glows, 10px dot grid at white 7%. auth_visual.dart: tilted spend card on the theme-following hero surface (`HeroCard.decoration`, bars in `heroBar`, the tallest in the ember accent) with pulsing ember rings (still under "remove animations").
- auth_widgets.dart: `AuthTextField` (label above, solid squircle, 1px border, 1.5 focused or error, no glow, eye toggle with fixed room), `AuthTitle`, `AuthTopBar` (back or brand mark, step bar), `AuthButton`, `ModeLink`, `AuthMessage`, `PasswordChecklist`, `squircle()`, `AuthLookScope`.
- (sign_up_form.dart) the password step ends with `LegalAgreement` (Terms and Privacy policy links, one short wrapping line: a taller block pushed the field error off the short test phone).
- sign_in_form.dart: under the password, a "Forgot password?" text button (48dp, hint "Opens the browser") opens `${webUrl}/forgot-password` in the phone's browser (`forgotPasswordUri`, `openInBrowser` through `urlOpenerProvider` in `lib/core/legal.dart`); reset happens on the web only. If no browser opens, the form message says where to go.
- sign_in_form.dart, sign_up_form.dart: the two forms. Sign-up has three steps; the email step calls `AuthApi.emailAvailable`; a server error goes back to its step.
- sign_up_steps.dart: pure rules (name, email, password 10 to 128, not the email), steps, checklist. auth_errors.dart: ApiException into form and field messages (INVALID_EMAIL_OR_PASSWORD, USER_ALREADY_EXISTS, RATE_LIMITED with seconds, VALIDATION_ERROR issues).
- reauth_sheet.dart: `showReauthSheet`, `ReauthSheet`, `reauthSignedOutText`, `reauthNotFreshText`: the bottom sheet a 401 or 403 `SESSION_NOT_FRESH` opens over the current route ("You've been signed out. Sign in to continue. Your changes are kept."): the signed-in email, a password, Sign in (same person: `reauthenticate` stores the cookie in place and the failed call is sent again; someone else: `completeSignIn` wipes) and Sign out instead (push torn down locally first, `teardownForSignOut(tellServer: false)`, then `endSession(keepSaves: true, tellServer: false)`: the waiting entries and drafts stay encrypted for the same person, as the sheet's "Your changes are kept." says). With no owner known and entries waiting, Sign in asks "Send N waiting entries to this account?" (not dismissible by a tap outside or the system back, a `PopScope`; Delete them in the expense colour wipes, Send keeps and sends; the text says deleted entries can't be brought back). Shown by `ReauthCoordinator` (`lib/core/auth/reauth.dart`), registered in `lib/app.dart`.

## Talks to
- `lib/core/auth/`: `authApiProvider`, `completeSignIn` (cookie into native storage, renews the client, clears the home cache, drops the old account's data), `sessionNoticeProvider` (shown once on sign-in), `authLookProvider`. Web API: `POST /api/auth/sign-in/email`, `sign-up/email`, `sign-up/check-email`, `GET /api/config`.

## Rules and gotchas
- Colours only from tokens. Fields use `DecoratedBox` so the border width change cannot move text. Layouts use `SliverFillRemaining` and `Expanded`, no fixed widths, and are tested at 200% text on a short phone.
- The cookie is never held in Dart longer than the call; native storage keeps it (`setCredentials(apiUrl, cookie)`).
- Look is cached in prefs (`pref.authLook.v1`), refreshed at start and on resume, never awaited by a screen.
- A 401 no longer signs out at once: only Sign out, the start-up check finding no session (`validateStoredSession`) or another account signing in wipes the phone.
- `GET /api/config` is one shared request (`appConfigProvider`, 5 minute TTL) for the look and the screenshot policy.

## Tests
- `test/verify_email_test.dart` (Forgot password? in both looks, light and dark, 200% text, 48dp, semantics, no browser).
- `test/auth_logic_test.dart` (cookie parsing, steps, errors, look), `test/auth_screen_test.dart` (both looks: validation, wrong password, success, sign-up steps, 200% text).
- A start-up session check or 401 tick that finds the session dead signs out but keeps waiting entries and drafts for the same person (`endSession(keepSaves: true)`, `sessionEndedWithSavesNotice`); another person's sign-in wipes them.

## Last changed
Spacing re-audit R9: "Forgot password?" uses `inlineLinkStyle(edge: end)` (ends on the field column); "Forget waiting entries" uses the start edge.
HIG audit wave 2 (H6, P7): both looks draw `fieldBorder` on fields (3:1 over the backdrop and the ember glow), the empty step-bar segment is `fieldBorder` too; the reauth password has the same show/hide eye as sign-in; Lucide icons.
Spacing group 1: full-screen side margin 24 (`AppSpace.l`, was gutter + 4).
Checked for the glide: auth has no tab or segment switch (sign in and create account swap through a text button; `_Segment` is the sign-up step progress bar), so nothing to convert;
Design audit group 1: the password eye scales with the text; the send-saves dialog uses `AppAlertDialog` (ink Send, red Delete them);
Password reset and email verification (Forgot password? opens the web page; `SignedInUser.emailVerified`, default true when the server leaves it out);
Ticket 56 (re-auth sheet over the current screen; shared config fetch);
Ticket 55 (the sheet look's spend card follows the theme; the backdrop keeps its own graphite);
Expo to Flutter move (Trace API sign-in replaces the old URL and API key Connect screen).

Type: auth titles are the theme roles (`displaySmall` on the dark look, `headlineSmall` on the sheet look) with no size override; field labels `labelMedium`, errors `bodySmall`; the picture's mock figure is `MoneySize.large`.

Sheets (spacing group 4): Sign in again has a Cancel on the left (same outcome as a swipe down: dismissed), disabled while busy.

HIG audit wave 3 (H8, H12, H19, P7, W1): "Forget waiting entries" (was saves); the session notice says "waiting entries".
