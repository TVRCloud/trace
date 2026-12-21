# Home screen widgets

What Android expects of a widget in 2026, which kinds fit an expense app, and what this app ships and
deliberately leaves out. Researched for ticket #148 (October 2026); background refresh added in ticket 153. Code map: the widget `CLAUDE.md` in
`android/app/src/main/kotlin/com/trace/app/widget/`.

**Status (Today widget, issue #44):** three widgets ship: Quick add, Recent activity and Today (default 2x1; resizes to 2x2, 4x1 and 4x2). Today is the only one with a background refresh (`TodayRefresh`, WorkManager) and the only one using Material You system colours on Android 12+. The old Left today widget, store, presenter and `update` message are deleted (an earlier install's `widget_snapshot` file is wiped). Design, market study and decisions: `docs/research/today-widget.md`; the Dart side is `buildTodayData` in `lib/core/today_data.dart` and `lib/core/widget_sync.dart`. Sections below that describe removed parts are history.

## What the platform asks of a widget

Sources are the Android developer pages linked in each line.

- **Sizing.** Give a default size in launcher cells (`targetCellWidth` and `targetCellHeight`, Android 12+, with
  `minWidth`/`minHeight` as the fallback) and the range it can be resized to (`minResizeWidth`/`Height`,
  `maxResizeWidth`/`Height`, `resizeMode`). A widget n cells across is roughly 73n - 16 dp wide in portrait and
  66n - 15 dp tall in landscape, so one cell is about 57x51dp at the least. The container must fill its grid
  space edge to edge, with no custom outer padding, and change layout at breakpoints rather than scale.
  [Widget layouts](https://developer.android.com/develop/ui/views/appwidgets/layouts),
  [Widget design](https://developer.android.com/design/ui/mobile/guides/widgets/sizing).
- **Responsive layouts.** Android 12 added `RemoteViews(Map<SizeF, RemoteViews>)`: a few layouts, each valid from
  a size upward, so the launcher switches without waking the app. The older way is to read
  `OPTION_APPWIDGET_MIN_WIDTH/HEIGHT` in `onAppWidgetOptionsChanged` and pick a layout. Both are accepted.
- **System look.** Android 12+ widgets should use the system corner radius
  (`@android:dimen/system_app_widget_background_radius`) and the inner radius for nested shapes
  (`system_app_widget_inner_radius`), and may use dynamic colour (`Theme.DeviceDefault.DayNight`, or Material
  `Theme.Material3.DynamicColors.DayNight`). The top view should carry `@android:id/background` so the launch
  animates out of the widget. [Enhance your widget](https://developer.android.com/develop/ui/views/appwidgets/enhance).
- **Lists.** A collection widget uses `ListView`, `GridView`, `StackView` or `AdapterViewFlipper`, a
  `RemoteViewsService` with a `RemoteViewsFactory`, `setRemoteAdapter`, one `setPendingIntentTemplate` on the list
  and a `setOnClickFillInIntent` on each row (rows cannot have their own PendingIntents). The template must be
  mutable. Data refresh is `notifyAppWidgetViewDataChanged`. Keep the data outside the service instance. Android
  12+ also offers `RemoteCollectionItems`, which needs no factory but suits small lists.
  [Collection widgets](https://developer.android.com/develop/ui/views/appwidgets/collections).
- **Previews.** `previewLayout` (Android 12+, scalable, same layout as the widget with realistic values) with
  `previewImage` as the fallback below Android 12; Android 15 adds `AppWidgetManager.setWidgetPreview` with a
  `RemoteViews` the app generates (rate limited to about two calls an hour). A list needs its own preview layout
  with fixed rows, because a `ListView` is empty there.
  [Previews](https://developer.android.com/develop/ui/views/appwidgets/previews).
- **Configuration.** An optional configuration activity (`android:configure`) and `widgetFeatures`
  (`reconfigurable`, `configuration_optional`) for widgets that need a choice at placement.
  [Configuration](https://developer.android.com/develop/ui/views/appwidgets/configuration).
- **Updates.** `updatePeriodMillis` below 30 minutes is ignored; 0 turns the timer off. Prefer updates driven by
  what happened in the app, and `WorkManager` when a custom schedule is needed. Do full `updateAppWidget` calls
  sparingly and keep receiver work short.
  [Advanced widgets](https://developer.android.com/develop/ui/views/appwidgets/advanced).
- **Lock screen.** `widgetCategory="keyguard"` is deprecated and not honoured on current Android, so a widget lives
  on the home screen only and this app asks for nothing else.
- **Quality.** Google's widget quality tiers want a distinct name and description in the picker, an accurate
  preview, filling the grid, resizable to 2x2 or 4x2 where it makes sense, readable contrast, a light and a dark
  look, and content that stays fresh.
  [Widget quality](https://developer.android.com/docs/quality-guidelines/widget-quality).
- **Accessibility.** Content descriptions on every control and row, touch targets of at least 48dp, text that
  ellipsizes or shrinks at large font sizes, and 4.5:1 contrast. (Material accessibility guidance; this repo's own
  rule is the same, see `test/contrast_test.dart` and `test/widget_colors_test.dart`.)

## Glance or RemoteViews

This app already draws its widget with RemoteViews and writes the numbers over Pigeon from Dart into an encrypted
store, so it stays native. Jetpack Glance is a Compose-style Kotlin layer that is still turned into RemoteViews at
the end; using it would add Compose to a Flutter app whose UI is not Compose, and the `home_widget` Flutter plugin
would put the widget's data in plain shared preferences, which the privacy rules here forbid (every figure is
encrypted with a Keystore key and wiped on Disconnect). Glance would save some layout code but not the part that
costs the effort here (privacy rules, staleness, the data bridge), so the cost is not worth it. Revisit if the
widgets grow interactive state (toggles, per-widget configuration).

## What finance apps ship, and what this app builds

| Widget type | Seen in finance apps | This app | Why |
| --- | --- | --- | --- |
| Left to spend today | Most budgeting apps | Built (`Left today`, 4x1 and 2x2) | The daily limit is the core number; shipped earlier (#138) |
| Quick add shortcuts | Money managers, banking apps | Built (`Quick add`, 4x1) | Adding is the most frequent action; costs no data, so no privacy exposure |
| Recent transactions list | Most | Built (`Recent activity`, 4x3, scrolls) | Home already fetches the newest rows; shows merchant, category, day, amount |
| Upcoming bills | Subscription and banking apps | Not built | Needs the bills list synced and a due-date rule; a good next one once the three above are proven |
| Spend chart / trend | Analytics-heavy apps | Not built | Charts as RemoteViews need bitmaps (memory limits on newer Android) and little can be read at widget size |
| Account balances | Banking apps | Not built on purpose | Balances are the most sensitive figure; a home screen is seen by others, and the net balance has no "left to spend" meaning |
| Scan receipt | Expense scanners | Not built | The app has no scan-to-add flow (receipts attach to an entry); a shortcut to nothing is noise |
| Goals progress | Savings apps | Not built | Low frequency; the Plan tab covers it |
| Lock screen widget | Rare | Not possible | Keyguard widgets are gone |

## The set this app builds

Each widget places small and grows only if the person stretches it.

| Widget | Picker name | Cells (default, min resize) | Updates | Tap |
| --- | --- | --- | --- | --- |
| Today | Today | 2x1 default; 2x2, 4x1 and 4x2 by resize (max about 4 columns by 2 rows) | 30 minutes, every write from the app, then in the background: hourly (network, battery not low), at local midnight + 1 minute, after a captured payment that made a transaction, on a tap of the Updated row, on placement | Body opens Home, the round `+` (4x1, 4x2) opens the add sheet on Spent, the Updated row (2x2, 4x2) refreshes; on 2x1 and 4x1 the whole card opens the app |
| Quick add | Quick add | 3x1 (about 2.5 to 5 columns, one row) | Never on a timer (`0`); the app redraws it | Spent, Received, Moved open the add sheet on that tab |
| Recent activity | Recent activity | 2x2 (2x2 up to about 6 rows, where its eight rows are all shown) | 30 minutes and on every write | Header and rows open Activity, `+` opens the add sheet |

Each is its own receiver and `appwidget-provider` file, so the picker lists them with their own name,
description and preview.

Stretch review of the others: Left today already has its 2x2 layout (figure, note, bar, Add), so it is capped at about
four columns by two rows rather than given data it does not hold (spent today beside a limit with rollover cannot be
worked out from left today). Quick add is one row of buttons, resizable wider only, up to about five columns (where
the labelled chips already fit). Recent activity fills any height with rows and is top-aligned; it is capped at about
six rows' height, where its eight rows are all visible.

### Decisions

- **Privacy is one rule set** (`WidgetPrivacy`, `WidgetPresenter`, `RecentPresenter`; all pure
  and unit tested): the no-data and disconnected states come first, then flags never told (fail closed: "Open the app once to set up"), then Hide balance, then old
  numbers. With Hide balance on, no amount is drawn on any widget and the second line says "Hidden by Hide balance".
  The app lock does not hide amounts (ticket 162): a widget exists to be read without opening the app, so only Hide
  balance masks. Old snapshots (codecs `w2`, `m2`, `r1`) carried an app-lock flag and now read as no data, so a copy
  written under the old rule never masks. Recent activity keeps the
  merchant, category and day and replaces each amount with `••••`: the person chose to hide amounts, not what
  they bought. If that is wrong for someone, the whole list is one line in `RecentPresenter` to hide instead.
- **Disconnect** clears every widget's store at once; removing the last widget of a kind wipes that kind's store
  (`onDisabled`). Each kind has its own encrypted store and Keystore key, so removing one widget never wipes
  another.
- **Staleness** follows the first widget: numbers older than a day are not drawn ("Open the app to refresh").
- **Nothing numeric travels in an intent.** A button carries only an action name (`add`, `income`, `transfer`,
  `activity`, `budgets`); the app opens the screen once it is unlocked and signed in, and drops it when signed out
  or after 30 seconds. The list rows use one mutable template with an explicit component and an empty fill-in.
- **Look.** One card surface (`widget_surface`: the Home slab's card colour, a 1dp hairline in `line2`, the system
  corner radius), concentric inner shapes (chips use the system inner radius, the round buttons are discs), one
  accent (the app's primary) for the Add `+` only, quiet `ink2` captions, a bold figure with slightly negative
  tracking, income green and expenses red as in Activity, a kind icon (the Quick add arrows) on each Recent row.
  Insets are 16dp for text-led widgets and 8dp where chips sit in the card, so the two sets of corners nest.
- **Colours** are the tokens in `widget_colors.xml` with night values; no raw colour elsewhere and no colour read
  at draw time (a runtime colour would stay stale after a light/dark switch; the amount colour is chosen by
  showing one of three views). Dynamic colour is not used: the widgets keep the app's own look and contrast
  (`test/widget_colors_test.dart` checks 4.5:1).
- **Radius**: `@dimen/widget_corner` and `widget_inner_radius` resolve to the system radii on Android 12+ and to the
  first widget's 22dp and 14dp below.
- **Layout by size** uses the launcher's size options, as the first widget does, rather than the size-mapped
  `RemoteViews`. Two numbers to know: a portrait phone gets its real height as `OPTION_APPWIDGET_MAX_HEIGHT` (about
  96dp for one row on a Pixel; `MIN_HEIGHT` is the landscape figure, about 43dp) and its width as `MIN_WIDTH`
  (about 180dp for two columns). `WidgetSizing` holds the breakpoints: Quick add shows labelled chips from 320dp wide
  and 80dp tall (else three round 48dp icon buttons);
  Recent activity drops each row's icon and puts the amount under the merchant below 200dp wide (the header then
  reads "Recent"); Left today picks its taller layout from 90dp of `MIN_HEIGHT` and hides `+` under 160dp wide.
- **Previews** are `previewLayout` (Android 12+) plus a drawn `previewImage` for older launchers. The preview is
  drawn at the widget's default cells, so each preview layout is the layout for that size (Left today uses the
  one-row layout, so its Add button is whole); Recent activity has a separate static layout with five sample rows in
  the narrow row design. Generated previews (Android 15) are not used: sample
  figures are right for a picker and a generated one would need the person's own numbers before sign-in.
- **No configuration activity**: nothing needs choosing at placement.

## Today widget

What it says (`TodayPresenter`, every row unit tested): with a plan or daily limit "Left today" and the amount left, with
"₹1,240 spent of ₹2,000" under it and a 4dp bar (2x1); past the amount "Past today's amount" (Home's words), the figure is
how much past, in the expense colour; with no plan "Spent today" and "₹X this month"; nothing spent: "Nothing spent yet
today". The figures are chosen exactly as Home does (`TodayOverview.parse` in Kotlin, `buildTodayData` in Dart, both
checked against `test/fixtures/widget_today_overview.json` and `widget_today_expected.json`).

Sizes add layers: 2x1 caption, figure, note, thin bar (dropped under 92dp of height); 2x2 the week strip (seven level-list
bars, an allowance hairline fixed at two thirds of the height, day letters, today bold; a day at 1.5 times the amount or
more is full height with a notch) and an "Updated 2:40 pm" row that is its own 48dp tap target; 4x1 figure block, strip
and a `+`; 4x2 taller bars, "Under on N of M days" and the updated row. With no daily amount the bars scale to the week's
largest day and there is no line.

Freshness: always says when it was updated (small sizes swap the note for the time once the figures are over an hour
old). Refresh triggers are in the table above. A 401 says "Open Trace to sign in again" and stops; network, 408, 429 and
5xx retry with backoff (6 tries) and keep the last figures. Figures older than 24 hours, or from an earlier local day,
are not drawn.

Privacy order (`TodayPresenter`): no data (Loading while the first refresh runs after placement, else "Open the app to
refresh"), disconnected, flags never told ("Open the app once to set up"), signed out, stale, Hide balance. Differences
from the other widgets, by decision: Hide balance masks every amount ("••••", "Amounts hidden") but KEEPS the bars (they
show shape, not rupees); stale is checked before Hide balance so an old week never looks live. The app lock does not hide.

Look: Android 12+ takes surface, text and track from the wallpaper (`system_neutral1_10/900`, `system_neutral1_900/50`,
`system_neutral2_700/200`, track `system_neutral2_100/800`) through `widget_today_*` colours; before that the app's
widget tokens. Over (expense) and the `+` disc keep the app's colours. The picker uses `previewLayout` with sample figures
only.

## Data the widgets read

No server route was added. Home asks for the eight newest transactions (the route already allows up to 20; Home
still shows three).

Today is fed by the overview Home already loads (`buildTodayData`) and by its own background `GET /api/overview`. Recent activity is fed by Home: the newest rows of `latest` (`buildRecentData` in `lib/core/widget_sync.dart`).

## Not built

A budgets widget (budgets stay in the app; the first "This month" design was dropped), a configuration screen, size-mapped layouts, generated previews, a bills or chart widget, balances, a lock screen
widget, Glance or the `home_widget` plugin. Reasons are above.
