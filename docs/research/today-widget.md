# Today widget (issue #44)

Research and design direction for the Android home screen widget about today's spending. There is no code yet; this
note is for the owner's go. Written December 2026 and revised the same week after a market study.

Background: `apps/mobile/docs/widgets.md` and the widget `CLAUDE.md`. Quick add and Recent activity ship; the Spent
and Left today widgets were removed in wave 2.2.

Mockup: [Today widget canvas](https://claude.ai/artifact/DQ3PQbGZYxtLNccdYCaA5G), private to the owner. It shows every
size in light, dark and wallpaper colours, and every state.

## The answer in one paragraph

The widget leads with the number people act on:

- **With a plan or daily limit:** "₹760 left today", with "₹1,240 spent of ₹2,000" under it and a thin bar.
- **Without one:** "₹1,240 spent today", with this month's spending under it.

The bigger sizes add this week as seven bars with a line at the daily allowance. No budgeting app we found ships that
on Android. It is the widget's signature.

It updates within seconds of a bank SMS, at midnight and every hour. It always says when it was last updated, and a
tap on that line refreshes it. With Hide balance on, it hides every amount but keeps the bars. It follows the
wallpaper's colours on Android 12 and later, so it meets Google's top widget tier.

## What the market ships (December 2026)

Three research passes covered 30 apps and Google's and Apple's guidance; sources are listed at the end.

| App | Widget relevant here | Platform | Notes |
| --- | --- | --- | --- |
| Copilot Money | Daily Spending vs budget, plus 7 more | iOS, Mac | Hidden entirely when Face ID is required; the pace line is only in the app |
| Monarch | Budget ring with amount left | iOS, Android | Option to hide amounts and keep only the ring |
| YNAB | Category balances (1, 3 or 7) | iOS, Android | Tapping a category opens Add with that category filled in; Android must re-add the widget to change it |
| Rocket Money | Safe to Spend | iOS only, paid | Blank unless the app is opened every 30 days |
| Quicken Simplifi | Available to Spend (month) | iOS only | Users report it stale for months ($6k shown, $2k real) |
| Today's Budget, Daily Budget, Pennies | One daily amount; "Available today" and "Spent today" | iOS only | Rollover; turns red when over; users say the widget "staring at me all day" keeps them in check |
| Cashew | Net total, net total with `+`, shortcuts | Android | Theme and background opacity setting; refreshes once a day unless the app pushes |
| Bluecoins | Balance, add, calendar, spend summary | Android | Can require the app PIN before widgets show |
| Money Lover, Spendee, Realbyte | Add grids, wallet overview, quick entry | Both | Money Lover cannot hide the balance |
| Paytm, Jupiter, CRED | Scan and pay launchers only | Android | No Indian app shows today's spending; Jupiter users ask for money in/out widgets |
| BankBalanceWidget (open source, India) | Spent today, week, month from SMS | Android | Updates the moment an SMS arrives; tap to reveal |
| Monzo | None now | UK | Users ask for "amount left per day"; its old widget stuck on an old period |

**Common patterns.**
- One hero number, usually "left" or "safe to spend", with small context under it.
- A ring or a bar for how much is used.
- Three widget families: a number, a list, and quick add.
- A tap opens the exact screen.

**What nobody solves well:**
1. **Stale numbers.** This is the most common complaint (Simplifi, Monzo, Rocket Money), and no app we found shows
   when the widget was last updated.
2. **A per-day allowance on Android.** Only small iOS apps ship it; the big apps work monthly.
3. **Privacy that keeps the widget useful.** Most apps either show everything or hide the whole widget. Monarch's
   "hide amounts, keep the shape" is the only middle path.
4. **The midnight reset.** No app documents it.

Trace is well placed for all four: SMS capture means the number moves within seconds, and the plan already works out
a per-day amount.

## What the platforms ask

**Google, [widget quality](https://developer.android.com/docs/quality-guidelines/widget-quality).** Corrected from the
first draft: the size rule belongs to Tier 1, not Tier 2.

- **Tier 3 (low quality):**
  - no name or preview;
  - no update after an action in the widget or the app;
  - cropped content.
- **Tier 2:**
  - layouts rearrange as the widget grows, and text does not just scale (WL-4);
  - the smallest size fits 48dp targets;
  - zero and signed-out states fill the space (WT-1);
  - a manual refresh where the data changes faster than the widget (WT-2).
- **Tier 1 (featured in the Play widget filter):**
  - fills the grid edge to edge;
  - resizes to 2x1 and at least two of 1x1, 2x2, 4x2 or 4x4;
  - **colour theming from the device or app (WC-1)**;
  - light and dark;
  - **a preview with sample content (WD-1)**;
  - a unique name and description;
  - the system corner radius;
  - **a loading state and errors shown on the widget (WS-3)**;
  - no custom settings entry;
  - **the system launch transition (WS-5)**.
- **Other Google guidance:**
  - [Material 3 Expressive for widgets](https://developer.android.com/design/ui/mobile/guides/widgets/style): bolder
    figures and headlines, Material colour roles so dynamic colour and dark mode work, and expressive shapes only
    for a call to action.
  - [Canonical layouts](https://developer.android.com/design/ui/mobile/guides/widgets/layouts) have text, toolbar,
    list and grid families but no chart layout, so the week bars are our own.
  - Remote Compose (I/O 2026) is Glance-only. The RemoteViews widget gets none of it, which is acceptable.
  - Android 17 caps widget bitmap memory. The bars use level-list drawables, not bitmaps.
  - [Gratitude case study](https://android-developers.googleblog.com/2026/05/how-gratitude-widgets-boosted-user-retention-25-percent.html):
    widget users kept the app 25% more. What worked was dynamic colour, flexible resizing, and offering to pin the
    widget from inside the app at the right moment.

**Apple HIG, `widgets.md` (October 2026), as principles:**
- a simple idea tied to the app's purpose;
- figures that change through the day;
- larger sizes add layers rather than stretch the small one;
- balanced density;
- never hide stale data behind a placeholder;
- a tap opens the right place.

Apple Design Award widget winners (2025) each have one idea, a curated palette and personality.

**Glanceability research.**
- Microsoft Research smartwatch studies found bars read fastest for comparing values (about 245 ms) and radial bars
  slowest (about 1.5 s). A ring suits one progress value, not a week.
  ([paper](https://www.microsoft.com/en-us/research/uploads/prod/2018/08/GlanceableVis-InfoVis2018.pdf),
  [replication](https://arxiv.org/html/2403.12343v1))
- Text is the weakest way to show progress to a goal.
- The allowance line is Tufte's sparkline "normal band": the reader spots the days outside it.
- Few's bullet graph (a bar against a target mark) is the one-value form, which suits today's bar.

## Design

### Hero: lead with what the person acts on

| Situation | Caption | Hero | Under it |
| --- | --- | --- | --- |
| Plan or daily limit, under | Left today | ₹760 | ₹1,240 spent of ₹2,000, plus a bar |
| Over today's amount | Over today | ₹340 (expense colour) | ₹2,340 spent of ₹2,000, plus a full bar in expense colour |
| No plan, no limit | Spent today | ₹1,240 | ₹18,400 this month |
| Nothing spent yet, with plan | Left today | ₹2,000 | Nothing spent yet today, plus an empty bar |
| Nothing spent yet, no plan | Spent today | ₹0 | Nothing spent yet today |

"Left today" is Home's hero word, so the widget and the app say the same thing. Issue #44 asked for spent today;
spent stays on the widget as the line under the figure, and is the hero when there is no plan. The daily amount is
`plan.perDay` (left to spend over days left, fixed for the day), so a cheap day raises tomorrow's figure and an
expensive one lowers it. That is the rollover users like in the iOS daily apps, with no extra rule. A daily limit set
in Settings wins, as on Home.

### Sizes

The default is 2x1, the project's small-defaults rule. It resizes to 2x2, 4x1 and 4x2 (Tier 1's rule), and each size
adds a layer.

**2x1 (default):** the caption, the hero, the line under it, and a 4dp bar of today against the allowance (the bullet
graph). The bar drops out when large text leaves no room.

```
┌──────────────────────┐
│ Left today           │
│ ₹760                 │
│ ₹1,240 spent of ₹2,000│
│ ▬▬▬▬▬▬▬▬▬▬▭▭▭▭▭      │
└──────────────────────┘
```

**2x2:** the same top without the thin bar (today's bar in the week strip takes its place), then the week strip with the
allowance line and day letters, then "Updated 2:40 pm".

**4x1:** the figure block on the left, the week strip in the middle, and a 48dp `+` on the right.

**4x2:** the figure block and `+` on the left. On the right are taller bars, then a note in words about the week
("Under on 3 of 4 days"), then the updated line.

### The week strip (signature)

- Seven slim bars for this week, using the person's week start.
- A hairline at today's allowance, fixed at two thirds of the height. Bars scale to it, so the line is a static view
  in RemoteViews.
- A day above one and a half times the allowance is clipped with a notch.
- Bars above the line use the expense colour. Crossing the line already carries the meaning, so it does not rest on
  colour alone.
- Today's bar is ink and its letter bold. Past days are ink2; future days are a short track stub.
- With no plan, there is no line and the bars scale to the week's largest day.
- Heights come from `setImageLevel` on level-list drawables (no bitmaps).
- TalkBack does not read the bars one by one. The body's description sums them up: "This week: under on 3 of 4 days".

### Freshness

- **Always say when it was updated.**
  - 2x2 and 4x2: an "Updated 2:40 pm" line at the foot.
  - 2x1 and 4x1: the time replaces the line under the hero once the number is more than an hour old.
- **Tap to refresh (WT-2).** The updated line is its own 48dp target and runs the refresh job.
  - On 2x1 the whole widget opens the app instead, which also refreshes.
  - The line shows "Updating…" while the job runs.
- **Triggers:**

  | Trigger | Why |
  | --- | --- |
  | The app writes (every Home load and every save, through the realtime dispatcher) | Same as Recent activity |
  | A bank SMS is captured and synced natively, and the sync created a transaction | Within seconds, app closed; the main way spend arrives |
  | Local midnight (one-off WorkManager job, network required) | "Today" resets; yesterday's figure is never shown as today's |
  | Hourly while a widget is placed (WorkManager, network, battery not low) | Catches web entries |
  | Tap on the updated line | The manual refresh Tier 2 asks for |
  | First placed (`onEnabled`) | Fills it at once; the widget shows a loading state until then (WS-3) |

- **What the refresh does.** It calls `GET /api/overview` with the session cookie the phone already holds natively
  (Pending writes and Push use it). That is the request Home makes, so there is no new route and no new server cost.
  - 401: "Open Trace to sign in again".
  - Network failure, 429 or 5xx: retry with backoff, and keep the last number with its time.
  - Nothing is logged.
- **Too old to show.** Numbers older than 24 hours, or from an earlier day once the midnight job has failed, are not
  drawn: "Open the app to refresh".

### Privacy

The existing `WidgetPrivacy` rules apply, in this order: no data, disconnected, flags unknown, signed out, stale, Hide balance. Stale comes before Hide balance so an old week never looks live while masked.

**Changed from the first draft:** with Hide balance on, the widget follows Monarch. Every amount is "••••", but today's
bar and the week strip stay. They show shape, not rupees, and they keep the widget useful on a shared screen. The line
under the hero says "Amounts hidden". If the owner prefers, hiding the bars too is one line in the presenter.

The app lock still does not mask (ticket 162). Bluecoins' "PIN before widgets show" is the same choice as Copilot's
blank widget, which its users dislike.

The preview never shows real amounts, since anyone can open the widget picker. It uses `previewLayout` with sample
figures; generated previews are not used.

### Look

- **Surface.** System corner radius, root `@android:id/background`, 16dp insets, filling the cell edge to edge.
- **Colour, Android 12 and later (WC-1, new).** The surface, text and track use the system's Material You neutral
  roles from the wallpaper:
  - surface `system_neutral1_10` / `_900`;
  - text `system_neutral1_900` / `_50`, and `system_neutral2_700` / `_200`;
  - track `system_neutral2_100` / `_800`.

  These are the roles Material pairs for contrast. The app keeps its own colours where they carry meaning: the
  expense red for over, and the `+` disc in the app's primary. Below Android 12, the app's tokens stay
  (`widget_colors.xml`, already contrast tested: ink 18.9:1, ink2 9.1:1, over 5.5:1 on light; 15.1, 8.6 and 6.7 on
  dark).
- **Type.** System sans. Caption 12sp medium. Hero bold with -0.02 tracking, auto-sized 22 to 36sp with tabular
  figures (`tnum`), larger than before in line with M3 Expressive. The line under it is 12 to 13sp. Rupees group in
  lakhs (`WidgetMoney` already does).
- **Motion.** None.
- **Name and description in the picker.** "Today": "What's left to spend today, or what you've spent, and your week at
  a glance."

### Taps

- **Body:** opens Home, which leads with the same figure. Before building, check whether Transactions filtered to
  today can be deep linked; if so, use it on a tap on the "spent" line of 2x2 and up.
- **`+`:** opens the add sheet on Spent.
- **Updated line:** refreshes.
- **Launch:** every tap is a direct `PendingIntent.getActivity`, so the system launch transition plays (WS-5).

### Getting it on screens (new)

Following the Gratitude case, offer the widget once, at the moment it is most useful: right after the person sets a
plan or a daily limit. The offer is a "Add the Today widget to your home screen" row with
`AppWidgetManager.requestPinAppWidget`. A second entry point is a row in Settings under Widgets. It is never a popup.

## Considered and left out

- **Scan and pay (UPI).** This is the Indian widget habit (Paytm, Jupiter, CRED), but Trace doesn't make payments.
  A button that opens another app's scanner is not this widget's job.
- **A ring.** It is slow to compare and right only for one value; the bar is the one-value form here.
- **Recent transactions on 4x2.** Recent activity already does that. Apple warns against filling a big widget with a
  second idea.
- **Configuration screen, opacity and theme settings.** Tier 1 says no custom settings entry; the system colours do
  the theming.
- **Glance or Remote Compose.** That would mean a Compose dependency in a Flutter app. The reasons in
  `apps/mobile/docs/widgets.md` still hold.
- **Widget engagement metrics** (Android 16 QPR2 `setAppWidgetEventTag`). This could be added later, kept on the device.

## Decisions (made by the lead, 2026-12-21; the owner asked the lead to decide)

1. **Design:** "Left today" first with a plan, "Spent today" without; named "Today"; 2x1 default, resizes to 4x2.
2. **Background refresh:** yes. After each SMS, at midnight, hourly while placed, and on tap; about 24 to 30 requests
   a day per phone, inside the free tier.
3. **Hide balance keeps the bars** (Monarch style). Amounts are masked; the shape shows no rupees and keeps the widget
   useful.
4. **Wallpaper colours on Android 12 and later**, the app's tokens below that. Red for over and the `+` keep the app's
   colours. This is what makes Tier 1, and Gratitude's numbers back it.
5. **Pin offer:** once, right after a plan or daily limit is set, plus a Settings row. Never a popup.
6. **Delete the old Left today store and presenter** in the same work.

Example on a home screen: the "The pick, on a home screen" artboard in the mockup canvas.

## Build outline (after go)

- **Kotlin:**
  - `TodayWidgetProvider`, `TodaySnapshot` (codec `t1`, Keystore alias `widget_today_key`);
  - `TodayPresenter`, pure and unit tested for every row of the hero table and every privacy state;
  - `WidgetRefresh` (the overview fetch and its outcomes);
  - the WorkManager jobs (midnight, hourly, on tap, on enable);
  - four layouts, a preview layout and `today_widget_info.xml`;
  - `values-v31` colours from the system roles.
- **Dart:** `widget_sync.dart` writes the today snapshot from the overview it already loads; a Pigeon `updateToday`
  call; the pin offer through Pigeon.
- **Capture:** after a sync that created rows, enqueue the refresh.
- **Tests:**
  - the presenter and bar scaling;
  - the layout class check (`widget_layouts_test.dart`);
  - the colour check for the pre-12 tokens;
  - QA matrix rows for each size, dark, wallpaper colours, 200% font, midnight, SMS within seconds, tap to refresh,
    and Hide balance.
- **Docs:** `apps/mobile/docs/widgets.md`, the widget `CLAUDE.md`, `docs/features.md` and `docs/progress.md`.

## Sources

**Google:**
- [Widget quality](https://developer.android.com/docs/quality-guidelines/widget-quality)
- [Quality tiers announcement](https://android-developers.googleblog.com/2025/03/introducing-widget-quality-tiers.html)
- [Play widget discovery](https://android-developers.googleblog.com/2025/03/google-play-enhances-widget-discovery.html)
- [Canonical layouts](https://developer.android.com/design/ui/mobile/guides/widgets/layouts)
- [Widget style](https://developer.android.com/design/ui/mobile/guides/widgets/style)
- [Generated previews](https://developer.android.com/develop/ui/compose/glance/generated-previews)
- [Engagement metrics](https://developer.android.com/develop/ui/compose/glance/metrics)
- [Advanced widgets](https://developer.android.com/develop/ui/views/appwidgets/advanced)
- [Enhance your widget](https://developer.android.com/develop/ui/views/appwidgets/enhance)
- [Gratitude case study](https://android-developers.googleblog.com/2026/05/how-gratitude-widgets-boosted-user-retention-25-percent.html)
- [Android Show 2026](https://android-developers.googleblog.com/2026/05/the-android-show-developers-cut-2026.html)

**Apps:**
- [Copilot widgets](https://help.copilot.money/en/articles/9834331-adding-widgets)
- [Monarch widgets](https://help.monarch.com/hc/en-us/articles/8611706513684-Using-Mobile-Widgets)
- [YNAB widget](https://support.ynab.com/en_us/ynab-widget-for-mobile-a-guide-HJPEEQYR9.md)
- [Rocket Money widgets](https://help.rocketmoney.com/en/articles/9217610-rocket-money-widgets)
- [Simplifi widgets](https://support.simplifi.quicken.com/en/articles/11366249-quicken-simplifi-mobile-app-widgets)
- [Simplifi stale widget thread](https://community.simplifimoney.com/discussion/comment/45938)
- [Cashew source](https://github.com/jameskokoska/Cashew)
- [Bluecoins widgets](https://ram.bluecoinsapp.com/guide/widgets/)
- [Today's Budget](https://apps.apple.com/app/id1593868439)
- [Daily Budget](https://apps.apple.com/pw/app/daily-budget/id6504949539)
- [Monzo widget thread](https://community.monzo.com/t/left-to-spend-on-home-screen-doesnt-match-budget-summary-screen/162974)
- [Monzo per-day request](https://community.monzo.com/t/show-amount-of-money-left-per-day/144162)
- [Monzo widget privacy thread](https://community.monzo.com/t/block-widget-displaying-balance/92523)
- [Paytm widgets](https://paytm.com/blog/payments/qr-code/paytm-home-screen-scan-pay-widget/)
- [Jupiter widget requests](https://community.jupiter.money/t/better-widgets-for-android/54678)
- [BankBalanceWidget](https://github.com/s-bhatla/BankBalanceWidget)

**Research:**
- [Glanceable visualisations (Microsoft Research)](https://www.microsoft.com/en-us/research/uploads/prod/2018/08/GlanceableVis-InfoVis2018.pdf)
- [Replication](https://arxiv.org/html/2403.12343v1)
- [Tufte on sparklines](https://www.edwardtufte.com/notebook/sparkline-theory-and-practice-edward-tufte/)
- [Bullet graph](https://en.wikipedia.org/wiki/Bullet_graph)

**Unverified:** pages for Monarch, Money Lover and Spendee returned 403, so their details come from search snippets.
The "Streak" canonical layout is reported by one source only.
