# Accounts
Purpose: the Accounts tab (third tab, `/accounts`). Net worth on the hero card, then list every account with its balance, add one, edit it (name, opening balance, colour, card details, digits of bank messages), archive it and bring it back, delete one no transaction uses, and change the order.

## Files
- accounts_screen.dart: `AccountsScreen({asTab})`. As the tab (`asTab: true`, from the router) it is a `LargeTitleScaffold` with the profile button and no back button; pushed it keeps `DetailScaffold`. Order on a phone: the `AccountsHero`, "What you own" and "What you owe" (`GroupedSection`s of `_AccountRow`: round tinted token, name, kind in words, balance on the right; tap edits, long press archives with Undo; each group ends with an `_AddRow`, "Add an account" or "Add a card" which opens the sheet on a credit card), "Change the order" (with two or more accounts), the Wallet (`WalletPager` and the detail under it), a folded "Archived accounts" row with its count. From 840 wide content the hero and the wallet sit in a 400-wide left column and the lists on the right. Pull to refresh reloads accounts and the trend; skeleton (`_Loading`, a `SkeletonRegion`); ghost-card empty state; failures through `AsyncView` (stale line or `ErrorState` with Retry).
- accounts_hero.dart: `AccountsHero` on `HeroCard` (no tap target): "Net worth", the figure counting up (the live accounts' balances added, blanked by Hide balance), the change in words with an icon (`changeText`), a 56px sparkline drawn in from the left (the line in the hero ink, only the end dot in the ember accent), the range switch (`SegmentedPills`, 1M, 3M, 1Y, All), a thin split bar and a legend with every amount in text. The trend and switch show once `accountsTrendProvider` has loaded. Pure `splitFromAccounts`, `SplitKind` (cash and bank, savings, investments, other assets, owed), `splitColor` (blue, teal, indigo, graphite, expense red: the web's hues, never the ember accent or the income green).
- wallet.dart: `WalletPager` (cards in a `PageView`) and `WalletDetail` (credit limit used bar and due day, or share of money held; Transfer, Edit and Archive; Transfer opens the add sheet on its Transfer tab with this account as From).
- account_sheet.dart: `showAccountSheet` (optional `type`) and `AccountForm`; add or edit with a live `AccountCard` preview, name, opening balance (a minus for what is owed), type tiles, colour swatches, card details (network, name on card, last 4 digits, limit, bill day, due day) for a credit card, plus, when the person has another live credit card, "Its own limit" or "Same as <card>" (a shared limit, ADR 0028: joining shows that limit and editing it changes it for both) and, on a shared limit, "Its own bill" or "One bill with the other card", the digits bank messages carry (up to 10, comma separated), archive and restore, Delete account when `hasTransactions` is false, a pinned Create or Save changes button.
- account_order_sheet.dart: `showAccountOrderSheet`, a `ReorderableListView` of the live accounts (drag by the handle), saved with `PUT /api/accounts/order`.
- account_style.dart: the eight colour swatches by key (`accountSwatches`), row colour (a type with no colour of its own wears its card's family), icon, subtitle ("Credit card ending 4242") and `accountOwes` (a card or below zero: the "What you owe" group).

## Talks to
- API (ADR 0024): `GET /api/accounts`, `POST /api/accounts`, `PATCH` and `DELETE /api/accounts/{id}`, `PUT /api/accounts/order`, `GET /api/accounts/net-worth?from=`, through `AccountsApi` (`lib/core/api/accounts_api.dart`), `accountsApiProvider`, `managedAccountsProvider` (`lib/core/accounts.dart`, every account incl. archived) and `accountsProvider` (live ones, `providers.dart`). The trend: `accountsTrendProvider`, `trendRangeProvider` (`lib/core/accounts_trend.dart`).
- After a change: invalidates `managedAccountsProvider` and `accountsProvider`, refreshes `homeProvider`.
- Reuses `AccountCard` (`lib/features/home/account_card.dart`) for the preview and `confirmDestructive`.

## Rules and gotchas
- The list is an `AsyncView` (`lib/shared/async_view.dart`): a refresh or a failed refresh keeps the accounts on screen (a failed one adds the stale line with Retry); the skeleton (`SkeletonRegion` "Loading accounts": hero and row groups) waits 300 ms and stays 500 ms; with nothing loaded the error says why by cause with Retry.
- Creates carry a UUIDv7 `id` made by the app (`newUuidV7`); one id per distinct set of values, so a retry returns the same account. No Idempotency-Key.
- The balance is opening balance plus transactions, so the opening balance is the only balance the form edits; a negative balance is money owed.
- The type is fixed once created (the API does not let it change): editing shows only the account's own type.
- A card's details are sent whole (`cardToJson`: every key, null for unset); `PATCH` replaces the object.
- Net worth is the live accounts added together; the trend is built backwards from today using `GET /accounts/net-worth` (days with a change only, `buildTrend`). With no transaction yet the line and switch are left out.
- Delete works only for an account no transaction uses (the API answers 409 IN_USE otherwise; its sentence is shown). Archive keeps the history.
- Colours are keys (`blue`, `amber`, ...), the same as the web; there is no way back to "no colour" from the form.
- Trace has no loans, so there is no "Lent and borrowed" row, and a cash account has no cash details page.
- The icon is not edited: the type's icon is drawn.
- A save shows a check for about half a second, then closes. Tests call `pump(1s)` after a save.
- `AccountCard.tint` (optional) recolours the preview card; Home does not use it yet, so the stored colour is still only drawn on the Accounts rows.
- (Ticket 56) `account_sheet.dart` and `account_order_sheet.dart` save through `SaveRunner`: retries with the same id, "Weak connection, still saving…", every error caught and the button reset. A create, edit or new order that cannot reach the server offers "Save when connection is back" (pending list; a transaction on a new account waits for it); archive and delete are never queued, and a delete of an account already gone counts as done. An edit sends `X-Base-Updated-At`; a 409 with `current` says "Changed on another device". The accounts lists come from the one shared fetch (`accountsLoaderProvider`), cleared after a write.

## Tests
- `test/accounts_test.dart` (API calls and parsing, UUIDv7, the trend maths, the hero and range switch, Hide balance, the groups, add a card, change the order, long press, the wide layout, screen states, add, edit, delete, archive, restore, and the screen and the form at 1x and 2x text in both themes).
- `docs/qa-matrix.md` rows 88, 90, 94 and 105.

## Last changed
Ticket 56 (saves that survive a weak connection: the shared `SaveRunner`, "Save when connection is back", base `updatedAt` on edits; ADR 0032);
States audit (`AsyncView` keeps the accounts through a failed refresh; skeleton from the shared primitives; Retry);
Ticket 55 (hero follows the theme; sparkline in the hero ink with the accent only on the end dot; split colours match the web);
Trace conversion (ADR 0024): the real `/api/accounts` (six types, card details, match digits, archive, delete when unused, reorder, net worth deltas).
