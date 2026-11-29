# Munshi
Purpose: voice assistant. A floating orb over every tab, and a home screen widget that opens the same card in a floating window over the home screen. Ask a question about your money ("what did I spend this week"); a popover answers from your own data.

## Files
- munshi_overlay.dart: `MunshiOverlay`, hosted by `AppShell` above the tabs. The orb (drag 1:1 from the grab point, snaps to the left or right edge on a spring with the flick's velocity, rubber-bands past the free area, dismiss zone at the bottom, position saved), tap to open, hold to talk, and the popover anchored to it. Tap outside or back closes.
- munshi_orb.dart: `MunshiOrb`, the drawn bead (ink body, lit rim, gold light that breathes twice on arrival, and a three-bar voice mark instead of a microphone that follows the voice level while listening).
- munshi_popover.dart: `MunshiPopover` and its states: first-time rationale, listening (live words, suggestion chips, type instead), answer (`HeroFigure`, one sentence, up to three `GlowBar` rows, Show transactions), no match, failure. `munshiSuggestions`.
- voice_light.dart: `VoiceLight`, the gold edge light that rises from the bottom of the screen with the voice (ignores touches).
- quick_window.dart: the home screen widget's floating window. `runMunshiQuick` (the Dart entry `munshiQuick` in `lib/main.dart`, started by `MunshiQuickActivity` on its own Flutter engine; no splash, realtime or sync), `MunshiQuickApp`, `MunshiQuickWindow`: a transparent page with the Munshi card at the bottom, a tap on the home screen behind (or back) closes it. Not connected shows a card with Open app. No fingerprint is asked here even with the app lock on (ticket 174): like the home screen widgets it is read without opening the app, and Hide balance still masks the figures. It never opens the app by itself: the card's Open app (and Show transactions, as "See them in the app") do, through `MunshiNative`.
- `lib/core/native/munshi_native.dart`: `MunshiNative` seam (open this app's phone settings, open the app, close the window) over the `expense_companion/munshi` channel (`MunshiChannel.kt`).
- munshi_controller.dart: `munshiProvider` (`MunshiPhase`: closed, rationale, preparing, listening, answered, noMatch, failed). `preparing` ("Getting ready…") lasts until the recogniser says it is hearing; a question that has stopped changing ends listening by itself (1s once a time is named, 1.6s when not yet, 2s for words that are no question yet; a voice still going, level above 0.3, holds it off), the way Siri ends a turn: long patience before the first word (10s, with quiet restarts), a short silence after the last one, and the answer shows at once from the words heard (the recogniser is cancelled, not waited for) so there is no Done button for voice, only for typing. Opens, listens, reads the words with the parser, holds the query.
- speech_service.dart: `SpeechService` seam over the `speech_to_text` plugin (`PluginSpeechService`), `speechServiceProvider`, `SpeechEvent`, `SpeechFailure`.
- ask_parser.dart: `parseAsk(text, now, categories:)`, pure Dart. Metric (spend, income, saved, balance, budget left, over budget, biggest expense, last N transactions, count), range (today, yesterday, this or last week with Monday as week start, this or last month, a named month, last N days, this year, a weekday; when two are named the first said wins), category (the person's own names plus a few aliases) or merchant. Anything it does not recognise is null: Munshi says it did not get it and offers examples, it never guesses a total. "Spent 200 on lunch" (a statement with an amount and no question) is also null.
- ask_answer.dart: `answerAsk` and `askAnswerProvider`. Works the figure out from the ledger and budgets already in the app; no new server route.

## Talks to
- Providers: `transactionFetcherProvider` (date, type, category and search filters; 5 pages of 100 at most, then the answer says "At least"), `accountsProvider` (balance, cards left out), `budgetsApiProvider` (budget left), `balanceHiddenProvider` (figures and the sentence are hidden), `activityFeedProvider` and `activityTabProvider` (Show transactions opens Activity with the same filter).
- Prefs (`lib/core/prefs.dart`): `munshiEnabledProvider`, `munshiRationaleProvider`, `orbSpotProvider`.
- Web API: only the existing `GET /api/integrations/transactions`, `/budgets`, `/accounts`.

## Rules and gotchas
- The microphone is asked only after the person taps the orb and reads the rationale. `RECORD_AUDIO` is declared in the manifest, with the `RecognitionService` query so `speech_to_text` can find the phone's recogniser.
- Android's recogniser may use Google's cloud unless an offline pack is installed; Settings > Privacy says so.
- The orb breathes twice and rests, not for ever: an endless animation stops `pumpAndSettle` in every shell test. Munshi tests move time with their own `_settle`.
- Figures are paise. Comparing windows: a running week or month is compared with the same days of the one before, a finished one with the whole one before.
- The answer never shows amounts while balances are hidden.
- Month totals are summed from ledger rows (capped at 500), not the stats endpoint; "At least" shows when capped.
- The orb stays visible while scrolling (unlike the tab bar): it is the way in. After 5 idle seconds it slips half behind its edge so it stops covering the amounts down the right of the lists; a touch brings it back. Tap: start, stop talking (while listening) or ask again (after an answer); hold to talk.
- The floating window closes when it stops being visible (`MunshiQuickActivity.onStop`: screen off, another app, the phone's Settings), so a window opened earlier is never still showing after a screen off; the system's own dialogs over it only pause it.
- The floating window is its own engine and process state: it must not take over the app's own events (`MainActivity.isQuickWindow`). It reads the saved key and prefs only.
- Choosing Type instead cancels listening (a late result or timeout cannot replace the field). Dropping the orb on the X closes the popover too. A recogniser that throws shows "Something went wrong". A pause after speaking keeps the words heard so far.
- Show transactions sets `activitySearchRequestProvider` so a merchant shows in Activity's search box.
- A count reads one page (the server total) and has no comparison. The orb is placed against the whole screen height, so the keyboard does not move it.
- Speech: dictation mode, `pauseFor` 3s, `listenFor` 40s; when the recogniser quits before any word (Android does after a second or two of silence) `PluginSpeechService` listens again quietly, up to 3 times. `ask_parser` first puts right what recognisers get wrong (`_heard`: call name, polite lead-ins, "this weak", "to day", "expanses", "month to date", rupee words).
- Saying only "hey Munshi" (`isCallNameOnly`, also "hey" plus one odd word the recogniser made of the name, but not "hi there" or "hey thanks") is a greeting: the controller listens again; "hey X what did I spend" has the lead-in dropped. The in-app card is glass at 94% body (at the default weight a bright button behind it showed through as a smear); the floating window's card is fully solid (nothing to blur). A wake word that works with the app closed is not built.
- Not yet: spoken replies, adding by voice, a wake word, follow-up questions, history, languages other than the phone's recogniser language.

## Tests
- `test/ask_parser_test.dart`, `test/ask_answer_test.dart`, `test/munshi_test.dart` (fake speech in `test/helpers/fake_speech.dart`; flow, rationale, errors, drag and snap, off switch, 1x and 2x text, light and dark, reduced motion).
- Pictures: `tool/shots/munshi_shots_test.dart`.
- `docs/qa-matrix.md` rows 237 to 250.

## Last changed
Ticket 182 (`MunshiOverlay.bottomClearance`: the shell gives the orb `AppLayout.bottomRoom` under it when the tabs are in a side rail);
Munshi voice assistant (first version).
