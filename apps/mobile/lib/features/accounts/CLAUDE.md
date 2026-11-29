# Accounts
Purpose: the Accounts tab (third tab, `/accounts`). Net worth on the hero card, then list every account with its balance, add one, edit its name, colour and card details, archive it, and bring an archived one back.

## Files
- accounts_screen.dart: `AccountsScreen({asTab})`. As the tab (`asTab: true`, from the router) it is a `LargeTitleScaffold` with the profile button and no back button; pushed it keeps `DetailScaffold`. Order on a phone: the `AccountsHero`, "What you own" and "What you owe" (`GroupedSection`s of `_AccountRow`: round tinted token, name, kind in words, balance on the right, dropping under the kind at large text; tap edits, long press archives with Undo; each group ends with an `_AddRow`, "Add an account" or "Add a card or loan" which opens the sheet on a credit card), a "Lent and borrowed" row (pushes `/plan/loans`), the Wallet (`WalletPager` and the detail under it), a folded "Archived accounts" row with its count. From 840 wide content (tab on an expanded window) the hero and the wallet sit in a 400-wide left column (the wallet clipped so neighbour cards do not run under the lists) and the lists on the right. Pull to refresh reloads accounts and net worth; skeleton shaped like the hero and groups; ghost-card empty state; failure state (an old server says to update it).
- accounts_hero.dart: `AccountsHero` on `HeroCard` (the screen's one bold surface; tap pushes `/plan/net-worth`): "Net worth", the figure counting up (`HeroFigure`, whole rupees, blanked by Hide balance), the change in words with an icon (`changeText` from net worth), a 56px sparkline drawn in from the left (`chartXs`/`chartBounds` from `net_worth_chart.dart`, no gestures), the range switch (`SegmentedPills`, labels from `rangeLabel`: 1M, 3M, 1Y, All), a thin split bar whose parts grow in one after another, and a legend with every amount in text. Pure `splitFromWorth`, `splitFromAccounts`, `SplitKind` (cash and bank, savings, investments, other assets, owed), `splitColor`.
- wallet.dart: `WalletPager` (cards in a `PageView`, neighbours scale and dim with the finger, tick when the front card changes, page dots) and `WalletDetail` (credit limit used bar and due day, or share of money held; Transfer, Edit and Archive; Transfer opens the add sheet on its Transfer tab with this account as From, and is left out with a single account), plus Cash details on a cash card, which opens `/plan/cash`).
- account_sheet.dart: `showAccountSheet` (optional `type`: the type a new account starts on) and `AccountForm`; add or edit, a larger live `AccountCard` preview (glows and recolours with the chosen colour, swaps when the type changes), type tiles, network pills, colour swatches, card details, archive and restore, a pinned Create or Save changes button (`SheetPrimaryButton`, with a done check). Discarding asks first.
- account_style.dart: the colour swatches (`accountSwatches`, hex text the web also stores), row colour (a type with no colour of its own wears its card's family: a bank is graphite, not blue), icon, subtitle ("Credit card ending 4242") and `accountOwes` (card, loan or below zero: the "What you owe" group).

## Talks to
- Web API: `GET` (`?includeArchived=1`), `POST`, `PATCH /{id}`, `DELETE /{id}` on `/api/integrations/accounts`, through `AccountsApi` (`lib/core/api/accounts_api.dart`) and `accountsApiProvider`, `managedAccountsProvider` (`lib/core/accounts.dart`). Web side: `src/app/api/integrations/accounts/**`, `src/lib/account-service.ts`.
- After a change: invalidates `managedAccountsProvider` and `accountsProvider`, refreshes `homeProvider`. The `accounts` realtime resource also invalidates `managedAccountsProvider`.
- Net worth: `netWorthProvider` and `netWorthRangeProvider` (`lib/core/net_worth.dart`, `GET /api/integrations/net-worth?range=`). The range is shared with the Net worth page.
- Routes: `/plan/net-worth` (hero), `/plan/loans` (Lent and borrowed), `/plan/cash` (cash detail), all with `context.push`.
- Reuses `AccountCard` (`lib/features/home/account_card.dart`) for the preview and `confirmDestructive`.

## Rules and gotchas
- The hero uses the server's net worth when it has it (accounts, loans, holdings, things added by hand). With no net worth (an older server, a failure, or still loading) the figure and split come from the accounts, the line says "From your accounts", and the trend and range switch are left out. So the hero figure need not equal the sum of the rows.
- A new range keeps the old figures on screen, dimmed, until the new ones land.
- The split bar colours are a key only alongside the legend, which names every part with its amount. Parts with nothing in them are dropped; every part is at least a sliver wide.
- The range switch sits inside the tappable hero; `SegmentedPills` wins its own taps, but the hero's press scale still plays on them (same as the Overview hero).
- Tests tap the hero figure, not the hero centre (the centre can land on the range switch).
- The type is picked from inline tiles only when adding; an existing account shows just its own type (the server does not let it change).
- `AccountCard.tint` (optional) recolours the preview card; Home does not use it yet, so the stored colour is still only drawn on the Accounts rows.
- A save shows a check for about half a second, then closes. Tests call `pump(1s)` after a save.
- The balance is never edited: it moves only through transactions, and a new account starts at 0 (the web does the same). PATCH never sends `balance`.
- The server replaces `creditMeta` whole on update. So an edit sends the full card, including fields the form has no box for (APR, minimum payment %), and card details are editable only when the server sent them (`ManagedAccount.cardKnown`). Same for the bank-SMS digits (`smsKnown`).
- Server gap: `GET /accounts` does not yet return archived accounts, `creditMeta`, `smsLastFour` or `isArchived`. Until it does, the Archived section stays empty and an existing card's details cannot be edited here (name and colour still can). New cards can set their details. Ask the web repo for those fields; no app change is needed when it lands.
- The icon field is not edited: the web draws the type's icon and never reads it.
- A 404 means an old server: say to update it, never crash.
- Writes send one Idempotency-Key per distinct attempt; a retry of the same save reuses it.

## Tests
- `test/accounts_test.dart` (API calls and parsing, the hero from the server and from accounts, range switch, Hide balance, the tab's routes, the groups, add a card, long press a row, the wide layout, the split maths, screen states, add, edit, archive, restore, and the screen and the form at 1x and 2x text in both themes).
- `docs/qa-matrix.md` rows 88, 90, 94 and 105.

## Last changed
Ticket 196 (hero card colours; a negative net worth reads with a true minus and a thin space, `formatRupees`);
Ticket 194 (Accounts becomes the third tab: ledger net worth hero, own and owe groups, lent and borrowed, wallet below, two columns when wide); PR for ticket 61 (the money sign in typed amounts and chart labels follows the base currency, `currencySymbol(baseCurrencyCode)`); PR for ticket 93 (account sheet redesign); PR for ticket 38 (accounts manager); ticket 88 (wallet redesign).
