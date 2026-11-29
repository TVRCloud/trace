# Investments
Purpose: holdings (stocks, mutual funds, gold, fixed deposits, PPF, other) with what each is worth now against what went in, the split by kind and the SIPs coming up. Opened from Plan > Investments. There is no price feed: the person sets the value, except a fixed deposit, whose value the server works out from its rate and dates.

## Files
- investments_screen.dart: `InvestmentsScreen` (`DetailScaffold`; hero, by kind, SIPs coming up, one card per holding, the double count note; skeleton, a designed empty state, an "update the server" state and a retry; pull to refresh), `InvestmentsHero` (worth now counting up over a slab tinted by the gain, invested, gain), `KindBreakdown` (one stacked bar in one hue plus a row per kind; hidden when there is only one kind), `UpcomingSips`, `DoubleCountNote`, `doubleCountCopy` (lives in holding_sheets.dart), `InvestmentsEmpty`, `InvestmentsSkeleton`.
- holding_card.dart: `HoldingCard` (kind icon, name, units, value, gain, then a line each for FD maturity, SIP and when the value was set; tap opens it; TalkBack actions Update value, Edit, Archive), `GainText` (icon + words + colour), `gainColor`.
- holding_sheets.dart: `showHoldingDetail` over `HoldingDetailSheet` (figures, last manual values, Update value / Edit / Archive; pops a `HoldingAction` and the screen opens the next step), `showHoldingForm` over `HoldingFormSheet` (add or edit; kind chips first; a deposit asks principal, rate and two dates, anything else invested, optional units, current value and SIP), `showHoldingValueSheet` over `HoldingValueSheet` (total value, or price per unit when units are kept), the parsers `parseHoldingMoney`, `parseRateBps`.
- holdings_look.dart: pure helpers: `holdingIcon`, `holdingMoney`, `shownMoney`, `gainDirection`, `gainLine`, `gainSpoken`, `maturityLine`, `sipLine`, `rateLabel`, `ordinal`, `trimUnits`, `validUnits`, `validPrice`, `previewTotal`, `holdingErrorText`, `keyIsSpent`, `depositProblem`, `simpleInterestMinor`, `daysBetween`.
- Data: `lib/core/holdings.dart` (`holdingsProvider`, `holdingDetailProvider`, `holdingsApiProvider`) and `lib/core/api/holdings_api.dart` (`HoldingsApi`, `Holding`, `HoldingKind`, `HoldingSip`, `HoldingFd`, `HoldingsResult`, `HoldingTotals`, `KindTotal`, `UpcomingSip`, `HoldingDetail`, `SipInput`, `FdInput`).

## Talks to
- Web API (web PR #145, `src/app/api/integrations/holdings/`): `GET /holdings`, `POST /holdings`, `GET PATCH DELETE /holdings/{id}`, `POST /holdings/{id}/value`, `GET /holdings/sips`.
- Route: `/plan/investments`, pushed on the root navigator. Plan has an Investments tile (Money group) with the value and which way it moved.
- Realtime: the `holdings` resource refreshes the list and any opened holding, and net worth (`lib/core/realtime/realtime_dispatcher.dart`).
- Net worth shows the server's `holdings` asset row in its breakdown; `countNoun('holdings', n)` says "2 investments".
- Backup: `backupKinds` lists `holdings` ("Investments"). A restore adds holdings that are not there; archived holdings are trash and are never brought back.

## Rules and gotchas
- Amounts are integer minor units of the base currency (at most 1e13). Everything computed (value, gain, percent, FD interest, next SIP date) comes from the server and is shown as given; the only maths here is `previewTotal` (price times units, in whole numbers) for a hint, labelled "About".
- A fixed deposit takes none of units, invested amount, current value or SIP, and has no Update value. A non-deposit needs an invested amount; its current value defaults to it. Editing sends only what changed: `null` clears note, units and SIP; a deposit edit sends the whole `fd`.
- Units are a decimal string with up to six decimals, price a decimal string with up to four; both stay strings on the wire.
- A SIP is a reminder schedule. Nothing is paid or posted, and the copy says so.
- Archive asks first and cannot be undone: the server has no restore route.
- Do not enter the same money as an Investment account and as a holding: the warning is under the list, in the empty state and in the add sheet.
- Errors are plain words, never the server's text (`holdingErrorText`). By `error.details.errorCode`: `HOLDING_LIMIT` (code `CONFLICT`), `HOLDING_NOT_FOUND` (code `NOT_FOUND`), `NOT_ALLOWED`, `UNITS_REQUIRED`, `VALUE_NOT_SETTABLE`. The base currency refusal arrives as the top-level code `BASE_CURRENCY_ONLY_TWO_DECIMALS` with `details.errorCode` `UNSUPPORTED_BASE_CURRENCY`; either says it. A refused deposit is a 400 `VALIDATION_ERROR` with no errorCode and a zod flatten in `details.fieldErrors.fd`; each known reason (maturity not after the start, over 50 years, worth more than can be kept at maturity) is shown in its own words, an unknown one is the generic validation line. A 404 without `NOT_FOUND` means an older server.
- The three deposit reasons are checked before Save (`depositProblem`: maturity after the start, at most 50 years, principal plus simple interest at most 1e13), in whole numbers with the server's rounding. Names are at most 60 characters, notes 200, units at most 1,000,000,000 (six decimals), a price per unit four decimals; price mode needs units times price to stay at most 1e13 (`previewTotal`).
- Every write sends one idempotency key per distinct save. After the server has answered (a refusal or an error with a status) its key is spent and the next try gets a new one (`keyIsSpent`); only a lost answer (no connection, timeout) or "still being applied" keeps it, so that retry is applied once. Archive keeps one key per card in screen state; a not-found on the retry of a lost answer counts as archived.
- `holdingsProvider` and `holdingDetailProvider` are auto-disposed and wiped by `resetAccountData` (Disconnect and replace-key). Every write after an `await` is guarded with `ref.mounted`. A write also invalidates net worth.
- Gain is green up, red down, plain flat, always with an icon and a word or sign. The kind bars are one hue in steps (six kinds cannot be told apart by colour); the rows carry names, shares and gains.
- Hide balance masks every amount (dots, no count-up, "amount hidden" spoken); the percent stays. While hidden, the edit form and Update value never draw a stored figure: the invested or principal amount, the SIP amount and the current worth start empty with dots for a hint, and an amount left empty in an edit means unchanged. Units reveal wealth, so they are dots too (the card and detail subtitle, the detail Units row, the Update value "Now" line); the edit form's units start empty with dots, and left empty they mean unchanged, so units cannot be cleared from a hidden edit. An Update value needs a typed figure.
- Cards and rows stack above 130% text. The large title (shared `_LargeTitle`, `largeTitleScale`) shrinks just enough that "Investments" does not break inside the word at 200%, never below 1.3x (or the user's own size when smaller); a script with no spaces (CJK, Thai) is never shrunk. `test/large_title_test.dart`.
- `holdingsProvider.refresh` applies only the latest-started reload, so a slow older answer cannot overwrite a newer one.
- One `doubleCountCopy` (in `holding_sheets.dart`) names both an Investment account and a manual asset of kind Investment.

## Tests
- `test/investments_test.dart` (models, words and checks, API requests and keys, the screen at 1x and 2x text in both themes, loss, hidden, empty, old server, retry, add stock, SIP, deposit, failures and key reuse, update value by total and price, edit sends only changes, SIP off clears, archive confirm, realtime, Plan tile, Disconnect wipe).
- `docs/qa-matrix.md` rows 170 to 178.

## Last changed
Ticket 64 (Investments).
