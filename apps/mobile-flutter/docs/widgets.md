# Home screen widgets

What Android expects of a widget in 2026, which kinds fit an expense app, and what this app ships and
deliberately leaves out. Researched for ticket #148 (October 2026); background refresh added in ticket 153. Code map: the widget `CLAUDE.md` in
`android/app/src/main/kotlin/app/trace/money/widget/`.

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
| Spent today and this month | Expense trackers | Built (`Spent`, 2x1 up to any size, four layouts) | Today's spending is the number a person checks most; the month total sits under it. Stretched, it answers "am I on track today" with Left today, the last days and today's expenses. Budgets stay in the app |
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
| Left today | Left today | 2x1 (2x1 up to about 4 columns by 2 rows; a taller one gets the Add pill and the note) | 30 minutes and on every write | Body opens the app, the round `+` opens the add sheet (hidden when narrow) |
| Spent | Spent | 2x1 (2x1 up, no maximum: the flagship, four layouts below) | 30 minutes and on every write | Opens Activity; at 4x4 and up also the three add buttons and a list of today's expenses that scrolls |
| Quick add | Quick add | 3x1 (about 2.5 to 5 columns, one row) | Never on a timer (`0`); the app redraws it | Expense, Income, Transfer open the add sheet on that tab |
| Munshi | Munshi | 2x1 (2x1 up to about 4 columns, one row) | Never; it holds no data | Opens Munshi's floating window over the home screen, not the app; the window's Open app button opens the app |
| Recent activity | Recent activity | 2x2 (2x2 up to about 6 rows, where its eight rows are all shown) | 30 minutes and on every write | Header and rows open Activity, `+` opens the add sheet |

Each is its own receiver and `appwidget-provider` file, so the picker lists them with their own name,
description and preview. The Android class and layout names of Spent are still `Month*` (`MonthWidgetProvider`,
`widget_month.xml`): it replaced the first "This month" design and keeping the names kept the diff small.

### Spent: four layouts, and why

The job of Spent is a glance that answers "am I on track today, and how is the month going" without opening the
app. A person who stretches a widget expects more insight, not the same figure bigger and not a transaction dump
(Recent activity is the list widget). So each step adds a thing that helps answer that question and never takes
anything from the step below. Layouts are chosen from the size the launcher reports (`WidgetSizing.spentTier`; the
height is the portrait `MAX_HEIGHT`, the width `MIN_WIDTH`) with the text scale taken out of the height (at 200%
text the same dp holds half the lines), and are top-aligned: spare height is spare, never a block floating in a big
box. A block with nothing to say is hidden and the next one moves up (no empty slots).

| Tier | About | Chosen when | What it shows (top to bottom) | Data |
| --- | --- | --- | --- | --- |
| 1 | 2x1 | under 150dp of room | "Spent today" and the figure; "<month> this month" from 80dp | `spentTodayMinor`, `spentMonthMinor` |
| 2 | 2x2, 3x2 | 150dp and up, under 250dp wide | the above, then Left today ("₹380.00 left today", the bar in the ok, warn or over colour, "Over by X" past the limit; no bar and no line with no daily limit, the room goes to the expenses), then "Biggest today" with 2 to 4 expenses (merchant or category and amount) | `leftTodayMinor`, `dailyLimitMinor`, `alertAtPercent`, `rows` |
| 3 | 4x2 and up | 150dp and up, 250dp wide and up, under 360dp of room | left column: figure, month, Left today with "of X a day", the last days as seven bars (today in the accent, weekday letters; the bars take the spare height); right column: "Biggest today" with 3 to 5 expenses | `week` |
| 4 | 4x4 and taller, any height | 360dp of room and up, any width | figure, Left today, the last days, three add buttons (labelled chips from 320dp wide, else round icons: the same actions as Quick add, the app opens the add sheet after unlock and sign-in), a hairline, then today's expenses as a list that takes the rest of the height and scrolls (merchant over category, amount); `MonthWidgetService` feeds it | `rows` (up to 20) |

Spent has no maximum size. The other widgets do, because they have nothing more to say (below).

Accuracy rules (the figures are the server's, the rows are only rows):

- Spent today and left today are `spendLimit` figures from Home, never a sum of the rows.
- Home returns only the newest transactions (8; 20 while a tier 4 widget is placed), so the list of today's
  expenses may be cut. It is called "Biggest today" (sorted biggest first) only when it is certain it holds all of
  today's: Home returned fewer rows than asked, or one of them is from an earlier day. Otherwise it is "Latest today",
  newest first (a cut list sorted by size would show a wrong "biggest"). An empty list says "Nothing spent today" only
  when it is certain and Home's own figure is zero; an empty list that might be wrong says nothing.
- Transfers, income, recurring payments and the limit's excluded categories are not expenses here, the same rule as
  the spent figure. Amounts use the base currency's digits.
- The last days come from the stats answer the Analytics screen already uses (`GET /stats?month&year`, the
  `daily` list of this month), one extra request made only while a Spent widget big enough to show it (tier 3 and up)
  is placed, by the app and by the background job alike. It is the month so far: the first six days of a month show
  fewer than seven bars (one day is not a trend, so fewer than two bars hide the strip), and the previous month is not
  fetched (that would be a second request). Without an answer the strip is simply not drawn.
- Hide balance: the figure is dots, the expenses keep merchant or category with dots for amounts, Left today says
  "Left today ••••" and its bar and the strip show shape only (no value anywhere, also not spoken). The app lock does
  not mask. Never-told flags and stale numbers draw no Left today, no list and no strip, only the words; Disconnect
  and a new day (today zero, the day's list and strip gone, all of the limit left) follow the other widgets.

How the background job knows: the provider writes the biggest tier placed into `widget_meta` (`spentTier`, no
amount) at every draw, and the job asks Home for 20 rows only at tier 4 and for the stats only from tier 3. Stretching
a widget up to tier 3 calls the refresh job once, so the new part fills without waiting. The app asks the same
question through the host API (`spentTier`) and, at tier 4, asks Home for 20 newest transactions (the single Home
request; Home itself still shows three).

Stretch review of the others: Left today already has its 2x2 layout (figure, note, bar, Add), so it is capped at about
four columns by two rows rather than given data it does not hold (spent today beside a limit with rollover cannot be
worked out from left today). Quick add is one row of buttons, resizable wider only, up to about five columns (where
the labelled chips already fit). Recent activity fills any height with rows and is top-aligned; it is capped at about
six rows' height, where its eight rows are all visible.

### Decisions

- **Privacy is one rule set** (`WidgetPrivacy`, `WidgetPresenter`, `RecentPresenter`, `MonthPresenter`; all pure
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
- **Staleness** follows the first widget: numbers older than a day are not drawn ("Open the app to refresh"); This
  month also refuses last month's numbers on a new month ("New month: open the app to refresh"). Days left is
  worked out from the phone's date at draw time.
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
  and 80dp tall (else three round 48dp icon buttons); Spent shows the month line under the figure from 80dp tall;
  Recent activity drops each row's icon and puts the amount under the merchant below 200dp wide (the header then
  reads "Recent"); Left today picks its taller layout from 90dp of `MIN_HEIGHT` and hides `+` under 160dp wide.
- **Previews** are `previewLayout` (Android 12+) plus a drawn `previewImage` for older launchers. The preview is
  drawn at the widget's default cells, so each preview layout is the layout for that size (Left today uses the
  one-row layout, so its Add button is whole); Recent activity has a separate static layout with five sample rows in
  the narrow row design. Generated previews (Android 15) are not used: sample
  figures are right for a picker and a generated one would need the person's own numbers before sign-in.
- **No configuration activity**: nothing needs choosing at placement.

## Data the widgets read

No server route was added. Home asks for the eight newest transactions (the route already allows up to 20; Home
still shows three; the background refresh asks for one row only when just Left today is placed, eight with Recent activity or Spent, twenty with a tier 4 Spent). The Spent widget reads these from Home:

- **`spentTodayMinor`** is `spendLimit.today.spent` of `GET /home`, the figure Left today counts: this local day's
  expenses, with recurring payments, the daily limit's excluded categories and transfers left out (see
  `spentWindows` in the web repo's `src/lib/spend-limit.ts`). It is present whether or not a daily limit is set or
  paused. It is null only when an older server sends no `spendLimit`; the widget then shows the month alone.
- **`spentMonthMinor`** is `summary.stats.expense`, Home's month spending.
- **`leftTodayMinor`, `dailyLimitMinor`, `alertAtPercent`** are what Left today holds (the same rule: null with no daily
  limit or while it is paused). Home carries no per-day history, so the last days (**`week`**) come from the one extra stats
  request described above.
- **`rows`** are today's expenses out of Home's `latest`, **`rowsComplete`** whether they are all of today's.

Snapshot fields (Pigeon `WidgetMonthData`, Kotlin `MonthSnapshot`, text codec `m4`; `m3` copies read as no data until
the next write): `spentTodayMinor`, `spentMonthMinor`, `currencyCode`, `currencyExponent`, `updatedAtMillis`, `dayKey`
(the phone's local day, `yyyy-MM-dd`) and `monthKey` (`yyyy-MM`), `hidden` (Hide balance), `flagsUnknown`,
`leftTodayMinor`, `dailyLimitMinor`, `alertAtPercent`, `rows` (title, category, amount; at most 20), `rowsComplete`
and `week` (up to seven days of expense, oldest first, ending today). A background worker that writes this snapshot must use
the same fields and rules: store today's spending from the same `spendLimit.today.spent`, stamp `dayKey` and
`monthKey` from the phone's clock when it writes, and leave the reading rules to `MonthPresenter`: on a later local
day today reads as zero (not yesterday's figure), in a later month the month reads as zero, and numbers older than a
day are not drawn at all. The budgets are no longer read by any widget.

## Filling without the app (ticket 153)

A widget that shows nothing until the app is opened defeats the point of a widget, so the numbers are fetched in the
background. After a widget is added, and about every 30 minutes after that, each placed widget shows real data with
the app never opened, after the app was swiped away, and after a reboot.

### The two options, and why native

- **A. A native WorkManager job** fetches Home and the base currency with the saved key and writes the same
  snapshots the app writes (the stores are already native). Risk: the rules that turn the server's answer into a
  snapshot (left today under the daily limit, currency digits, today's and the month's spending, the local day and
  month stamps) exist twice and could drift.
- **B. A headless Dart entry point** (the `workmanager` plugin, which would also map to iOS BGTaskScheduler) reuses
  the exact Dart rules. Risk: a headless `FlutterEngine` does not run `MainActivity.configureFlutterEngine`, so the
  Pigeon host APIs the Dart code leans on (credentials, the widget stores) are not registered there and would have to
  be registered a second time for an engine with no activity; there is also a plugin and its start-up cost (a Dart VM
  per 30-minute run, in a process Android may kill), and a Dart isolate that cannot be tested on the JVM.
- **Choice: A.** On a sideloaded phone today the job must be cheap, survive the process being killed and run with no
  Flutter at all. The alerts check (#150) already proved the pattern: `CoroutineWorker`, `HttpURLConnection`, the key
  from `CaptureGraph`, 401/404/5xx handling. The drift risk is closed by tests instead of by sharing code: the rules
  live in one pure Kotlin builder (`WidgetBuilder`, `WidgetParsers`) that mirrors `lib/core/widget_sync.dart`, and 13 golden fixtures in `test/fixtures/widget_snapshots/` (server answer in, expected snapshot fields out, one JSON file
  per case) are asserted by both `test/widget_snapshots_fixtures_test.dart` and `WidgetBuilderFixturesTest.kt`. A rule
  changed on one side without the other fails a build. Both tests read the same files; add a case when a rule changes.
- **iOS.** WidgetKit extensions cannot run Dart either, and iOS refreshes through timelines and its own background
  tasks, so an iOS version would be a native Swift port of the same builder, tested against the same fixtures. Option B
  would not have made iOS free; the fixtures are what carries over.

### How it runs

- `WidgetRefreshScheduler`: unique periodic work `widget_refresh` (30 minutes, network connected, KEEP), started when
  the first widget of any kind is added (`onEnabled` of each provider), when the app is given a key, when the app
  writes widget data, and after boot or an app update (`BootReceiver`). Cancelled when the last widget of every kind is
  removed and on Disconnect. A unique one-time `widget_refresh_now` (KEEP) runs once when a widget is added, and also
  from `onUpdate` while a placed kind still has no data. A daily periodic `widget_refresh_midnight` first fires about
  a minute after the phone's next midnight (WorkManager may run it a few minutes early or late) so a new day and month turn over at once.
- `WidgetRefresher` (pure, tested on the JVM) does one run: Home only when a data widget is placed (eight rows only for
  Recent activity) and the base currency every run (it can change on the server; if it
  cannot be read the last known one is used, and the rupee default is never remembered). It re-checks the key and the
  placed widgets right before writing, under one process-wide lock shared with every widget store.
- Last writer wins by `updatedAtMillis`. The worker drops a result older than what is stored; the app's native write
  does the same, so a stale app write (a re-sent copy of old Home data) never replaces a newer background one. A stored
  time in the future is a wrong clock and never blocks. Flags are not subject to this: they always follow the app.
- Privacy: the worker reads Hide balance from `widget_meta` (written by the app at every start, on every write and on
  every change, widget placed or not), else from a stored snapshot, else writes the widgets as "Open the app once to
  set up" (a `flagsUnknown` field in the snapshot, codecs `w3`, `m3`, `r2`): never told means no amount is drawn, and
  one app launch clears it. It does not read the app's settings itself. After saving it re-reads the flags and patches the saved copies,
  so a flag changed while it ran is not lost.
- Outcomes: 401 clears every widget to "Not connected" (the reconnect state), sets the app's reconnect flag like the
  upload path and stops until the app reconnects; 404 (an older server) is quiet, widgets keep what they have; network,
  408, 429 and 5xx retry with WorkManager's backoff; other 4xx is a quiet success.
- A different key wipes every snapshot and the remembered flags before fetching (the key is compared as a one-way
  fingerprint, never stored). Nothing is logged (a test fails the build on any log call in these files).
- A Force stop in Settings is different from swiping the app away: Android cancels the app's jobs and clears its widgets until the app or a widget runs again. The first widget draw in a fresh process therefore also refreshes once (the launcher's own 30-minute update draws widgets, so it backs the job up).
- Limits: WorkManager runs inexact work in Doze and battery-saver windows, so "every 30 minutes" is the best case and
  the phone's maker may delay it further (the battery help screen applies). Between midnight and the one-minute-past
  run, or while offline, Left today says "New day: open the app to refresh" and numbers older than a day say "Open the
  app to refresh", as before.


## Not built

A budgets widget (budgets stay in the app; the first "This month" design was dropped), a configuration screen, size-mapped layouts, generated previews, a bills or chart widget, balances, a lock screen
widget, Glance or the `home_widget` plugin. Reasons are above.
