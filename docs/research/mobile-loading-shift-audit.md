# Android loading layout-shift audit (2026-12-15)

The owner reported big layout shifts on Android when screens load. This is a read-only audit of every screen's loading versus loaded layout, with a fix plan. Line numbers are from commit `d70b55d`.

## Root causes

1. **`AsyncView` renders nothing for the first 300 ms.** See `lib/shared/async_view.dart:84-97`; it returns `SizedBox.shrink()` at `:163`.
   - Every region starts at 0 px, grows to skeleton height, then changes again when data arrives.
   - This breaks states.md §2, which says the reserved slot is "invisible, never null".
   - The same happens on every family-key change (month or week arrows).
2. **Skeletons are guesses, not built from the real widgets.**
   - `SkeletonRows` (`widgets/states.dart:22-81`) uses fixed 14/8/11 px bars that don't scale with text size.
   - `SkeletonListRow` (`skeleton.dart:133-184`) is about 68 px tall with a 44 px tile. It is used where the real row is a `ListRow`: minHeight 52 with a 30 px `RowIcon`.
   - Many cards use a fixed `SkeletonBox(height: 118/150/220/316)`.
3. **Sections fed by a second provider pop in later.**
4. **Banners are inserted above content:**
   - `OfflineBanner` with `AnimatedSize` (`offline_banner.dart:102`, `app_shell.dart:114`);
   - Home's stale line and "Updated" line.

**Riverpod:** tabs use `StatefulShellRoute.indexedStack`, so they stay mounted and cached. Pushed screens use `autoDispose` providers, so they load cold on every visit:
- `creditSummaryProvider`, `weeklyReviewProvider`, `budgetsProvider`, `planProvider`, `trendsProvider`;
- the notifications providers, `accountsTrendProvider`, `managedAccountsProvider`.

`ref.invalidate` keeps the previous value. Home, Activity, Review and Plan don't use `AsyncView`; each has its own `switch`.

## Per screen

**Home**
- **"Updated" line:** at `home_screen.dart:161-168` it appears above the hero once `homeUpdatedProvider` is set. That provider is null on a cached start (`core/home.dart:367-374`), so every launch pushes the page down. This is the biggest single shift.
- **Stale message:** inserted above the hero at `:150-160`.
- **"Needs you":** `needs_you.dart:190-236` watches 6 providers, so its rows arrive one at a time, and it collapses to nothing when empty.
- **Hero skeleton** (`home_hero.dart:423-460`): fixed bars, and no slot for the `PlanRow` (`:407-414`).
- **Latest:** `SkeletonRows(count: 3)` stands in for 5 `LedgerRow`s.

**Activity**
- **Skeleton padding** (`activity_widgets.dart:83`): 24 px top padding, while the real first `DayHeader` uses `topPad: AppSpace.s`. The header style also differs: titleSmall versus labelLarge.
- **Filter changes:** `core/providers.dart:388` `setFilter` drops the rows, so every filter change shows the skeleton again.
- **Inserted above the list:** `ActivityReviewNudge` (`activity_screen.dart:151-154`), `SkippedSummary` (`:193-194`) and `StaleNotice` (`activity_screen_feed.dart:94-98`).

**Accounts**
- **Loading shape:** `_Loading` (`accounts_screen.dart:697-713`) doesn't match hero, lists, wallet and pager.
- **Late hero parts:** the sparkline and pills (`accounts_hero.dart:167-184`) appear only after `accountsTrendProvider` resolves, about 100 px of push.
- **Wallet detail:** `WalletDetail`'s `AnimatedSize` grows on `creditSummaryProvider` (`:217-240`).

**Credit cards and card detail**
- `CardsSkeleton` (`credit_cards_screen.dart:315-330`) uses fixed boxes.
- Card detail uses a fixed `SkeletonBox(220)` (`card_detail_screen.dart:45-57`).

**Plan**
- **Top section:** at `plan_screen.dart:125-131`, `_HeroSkeleton` (140 px) stands in for the month bar, hero, `MonthEndCard` and split card (`:140-154`).
- **Month change:** the month bar disappears.
- **`MonthEndCard`:** shows `SizedBox.shrink()` until its data arrives (`month_end_card.dart:24,28`).
- **Tiles:** each grows about 45 px (`:454,477,519-549`). The ring, figure and caption aren't reserved.

**Budgets**
- **Month swipe:** blank, then `_Loading` with fixed boxes (`budgets_screen.dart:196-207`).
- **Late regroup:** `planProvider` and `categoriesProvider` regroup the list into buckets later (`:86-89`).

**Bills:** the skeleton header is about 33 px against a real `SectionHeader` of about 58 px. The real `RecurringRow` has up to 3 lines plus actions (`recurring_row.dart:97,165-221`).

**Trends**
- **Month-start note:** inserted after load (`trends_screen.dart:124-129`).
- **Range change:** switching 6↔12 resets to the skeleton (`:45-48`).
- **Month pick:** picking a month blanks the tables (`:105-108`, `_RowsSkeleton` at `:271-288`).

**Weekly recap**
- **"Weekly limit":** appears when settings resolve (`weekly_review_screen.dart:125-143`).
- **Week arrows:** blank the screen.

**Review:** the skeleton (`review_screen.dart:311-327`) has no `DayHeader`, and the real rows are `ReviewTxnTile` cards.

**Notifications**
- **Rows:** the real rows wrap and are taller than the skeleton.
- **Action:** "Mark all read" appears after load.

**Settings**
- **Banner:** the reconnect banner is inserted at `settings_screen.dart:166-178`.
- **Rows:** the preference skeleton rows are 68 px against a real `ListRow` of 52 px (`preference_rows.dart:71-74`).
- **"Plan settings":** the row is added late (`:199-200`).
- **Sub-screens:** the sub-screens use centred spinners:
  - `sender_allowlist_screen.dart:117`
  - `unmatched_messages_screen.dart:130`
  - `bank_apps_screen.dart:59`
  - `check_capture_screen.dart:196`
- **Categories:** `categories_screen.dart:62-73` starts at 0 px.

**Notification settings:** the skeleton rows are 68 px against real rows of about 52 px (`notification_settings_screen.dart:268-290`).

**Sheets**
- **Update sheet:** a spinner, then the body, in a shrink-wrapped sheet (`update_sheet.dart:56`).
- **Breakdown sheet:** starts at 0 and grows twice (`breakdown_sheet.dart:43-49`).
- **Plan setup sheet:** `plan_setup_sheet.dart:188`.
- **Category grids:** `Skeleton(height: 120)` stands in for the real category grid (`add_transaction_chips.dart:65`, `recurring_sheet_pickers.dart:122`).

**Onboarding:** loads nothing remote; no issue.

## Rule (goes into states.md)

Every section's slot exists from the first frame, and a loading skeleton has the same structure and heights as the loaded widget at every text scale. A section fed by a second provider renders a same-height placeholder, never `SizedBox.shrink`. A key change (month or week) keeps the previous data, dimmed, until the new data arrives. Banners never push content on start; they push only on a real change of state.

## Test

`test/helpers/no_shift.dart`, run at text scale 1 and 2:
1. Back providers with `Completer` futures.
2. Record the dy of slot keys at 0 ms and again at 350 ms.
3. Complete the providers in different orders and settle.
4. Assert dy is unchanged (0.5 px tolerance; only the last section may grow).
5. Cover refresh and key change too.
