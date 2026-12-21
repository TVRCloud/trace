# Spent today widget (issue #44)

Research and design direction for the Android home screen widget that shows what you've spent today. No code yet:
this note is for the owner's go. Written December 2026. Background on widgets in this app: `apps/mobile/docs/widgets.md`
and the widget `CLAUDE.md` (Quick add and Recent activity ship; Spent and Left today were removed in wave 2.2).

## What the widget is for

One job: answer "how much have I spent today?" from the home screen, without opening the app. When the person has a
plan or a daily limit, the second answer is "how much is left for today". Everything else on the widget either
explains that number (the week around it) or acts on it (add a spend).

The single thing it should be remembered by: **the allowance line**. On the larger sizes, this week's days are slim
bars with a hairline at today's allowance, so a day that went over is visible at a glance, in context, without
reading a figure.

## Sources

- Google, [Widget quality tiers](https://developer.android.com/docs/quality-guidelines/widget-quality) (March 2025,
  [announcement](https://android-developers.googleblog.com/2025/03/introducing-widget-quality-tiers.html)). Tier 2:
  fill the grid bounds, resizable to 2x2 or 4x2, update after an action in the widget or the app, 48dp touch targets,
  contrast, intentional empty and signed-out states. Tier 1 adds the system corner radius, light and dark palettes,
  and no custom settings entry point. Tier widgets are listed under the Play widget filter.
- Google, [Canonical widget layouts](https://developer.android.com/design/ui/mobile/guides/widgets/layouts): a
  "text" layout (one fact, optional image) and a "toolbar" layout. This widget is a text layout that grows a chart.
- Google, [Generated previews](https://developer.android.com/develop/ui/compose/glance/generated-previews) (Android
  15+, about two calls an hour; also possible with RemoteViews via `setWidgetPreview`).
- Apple HIG, `widgets.md` (changed October 2026), read for principles that are not iOS-specific:
  - "Choose simple ideas that relate to your app's main purpose."
  - "Prefer dynamic information that changes throughout the day."
  - "Avoid expanding a smaller widget's content to simply fill a larger area."
  - "Balance information density."
  - Show content quickly "without hiding stale data behind placeholder content".
  - "Ensure that a widget interaction opens your app at the right location."
  - Brand elements are used so the widget needs no logo.
- Studio rules (frontend-design): one signature element, everything else quiet; sentence case; no all-caps labels; no
  joined meta strings; the big-number-over-label hero is a default, so it must earn its place.

## Data: one request, no new route

`GET /api/overview` (what Home already loads) carries everything:

- **Spent today:** `week.days[today].spent`. The figure must equal what Home shows; confirm it at implementation.
- **The week:** `week.days`, all seven days, later ones marked future. The bars come from this.
- **Left today:** `plan.leftToday` and `plan.perDay`, or `limits.daily` when a daily limit is set (it wins, as on
  Home).
- **This month's spend:** `month.spent`, used when there is no plan.

It costs no new server work and no extra CPU. The Workers Free request budget is not a concern at one call per
refresh.

## Keeping it fresh without opening the app

The issue asks for a refresh without the app. The phone already holds the session cookie natively: Pending writes and
Push registration use it. A Kotlin `WidgetRefresh` can call `GET /api/overview` the same way.

| Trigger | Why |
| --- | --- |
| The app writes a snapshot (every Home load and every save, through the existing realtime dispatcher) | Same as Recent activity today |
| A bank SMS is captured and synced natively (`POST /api/captures/sync` returns a created transaction) | The main way spend arrives for this owner; the widget moves seconds after the SMS, app closed |
| Local midnight (one-off WorkManager job, network constraint) | "Today" must reset; never show yesterday's figure as today's |
| Every 60 minutes while a widget is placed (periodic WorkManager, network, battery not low) | Catches spends added on the web |
| `updatePeriodMillis` 30 minutes | Redraw only (staleness words), no network |

The job runs only while at least one Spent today widget is placed. Outcomes:

- **401:** the widget says "Open Trace to sign in again".
- **Network failure, 429 or 5xx:** retry with backoff.
- **Anything else:** stop quietly.

Nothing is logged. A web-triggered push to refresh (FCM data message) would make web spends instant; leave it for #50.

## Sizes and layouts

Default 2x1 (the project's small-defaults rule). Resizable to 4x2, which meets Tier 2's "2x2 or 4x2". Each size shows
more of the same idea, never the small one stretched. Breakpoints use the existing `WidgetSizing` rule (portrait height
from `OPTION_APPWIDGET_MAX_HEIGHT`).

**2x1, slim (default):** today's figure, one line under it.

```
┌──────────────────────┐
│ Spent today          │
│ ₹1,240               │
│ ₹760 left of ₹2,000  │
└──────────────────────┘
```

**2x2:** the figure, then today's bar (spent against the allowance), then the week strip with the allowance line.

```
┌──────────────────────┐
│ Spent today          │
│ ₹1,240               │
│ ₹760 left of ₹2,000  │
│                      │
│ ▂ ▅ ▃ █ ▂ ▆ ▌        │
│ ─ ─ ─ ─ ─ ─ ─  line  │
│ M T W T F S S        │
└──────────────────────┘
```

**4x1:** the figure and note on the left; the week strip on the right; a 48dp `+` at the end.

```
┌────────────────────────────────────────────┐
│ Spent today         ▂ ▅ ▃ █ ▂ ▆ ▌      ( + ) │
│ ₹1,240              ───────────────          │
│ ₹760 left of ₹2,000                          │
└────────────────────────────────────────────┘
```

**4x2:** as 4x1, taller bars with day letters, plus a "₹18,400 this month" line. The `+` sits at the bottom of the left column.

## The words

| State | Caption | Figure | Note |
| --- | --- | --- | --- |
| Plan or daily limit, under it | Spent today | ₹1,240 | ₹760 left of ₹2,000 |
| Over today's allowance | Spent today | ₹2,340 | ₹340 over today's ₹2,000 (expense colour) |
| No plan, no limit | Spent today | ₹1,240 | ₹18,400 this month |
| Nothing yet today | Spent today | ₹0 | Nothing spent yet today |
| Data more than an hour old | Spent today | ₹1,240 | adds "As of 2:40 pm" in place of the month line |
| Hide balance on | Spent today | •••• | Hidden by Hide balance (no bars drawn) |
| Older than 24 hours, or from an earlier day | Spent today | none | Open the app to refresh |
| Flags never told | Spent today | none | Open the app once to set up |
| Signed out | Spent today | none | Open Trace to sign in again |
| Disconnected | Spent today | none | Not connected |

All in sentence case and the app's own words: "left" as on Home, "Hide balance" as in Settings. There are no middle
dots, arrows or all-caps labels.

The picker shows the name "Spent today" with the description "What you've spent today, and what's left if you have a
plan."

## Look

- **Surface.** The existing `widget_surface`: card colour, `line2` hairline, system corner radius (Tier 1), root
  `@android:id/background`. 16dp insets.
- **Type.** System sans. Caption 12sp medium `ink2`. Figure bold with -0.02 tracking, auto-sized 22 to 34sp
  (12sp floor). Tabular figures via `fontFeatureSettings="tnum"`, so the number does not jitter as it changes. Note
  12 to 13sp `ink2`.
- **Colour.** Tokens only (`widget_colors.xml`, mirrored from `tokens.dart`). Contrast was computed from the hex
  values:

  | Token | Light, on card | Dark, on card | Use |
  | --- | --- | --- | --- |
  | `ink` | 18.9:1 | 15.1:1 | figure, today's bar |
  | `ink2` | 9.1:1 | 8.6:1 | captions, past days' bars |
  | `over` | 5.5:1 | 6.7:1 | the "over" note, bars above the line |
  | `warn` | 4.0:1 | 9.7:1 | today's bar past the alert percent only, never text (3:1 is enough for a graphic) |
  | `track` | 1.2:1 | 1.2:1 | bar track and future days only, never meaning |

- **The allowance line.** Bars are scaled so the allowance always sits at two thirds of the strip's height. The line
  can then be a fixed 1dp `FrameLayout` (RemoteViews cannot place a line at a computed height). A day above one and a
  half times the allowance is clipped at the top with a notch.
- **Bar colours.** Bars that cross the line are drawn in `over`, so crossing the line carries the meaning and colour
  only repeats it. Today's bar is `ink` and its day letter bold. Past days are `ink2`. Future days are a track-coloured
  stub.
- **No plan.** The bars scale to the week's largest day, with no line.
- **Bar heights.** Set with `setImageLevel` on a level-list drawable, the old Spent widget's method, which needs no
  bitmaps.
- **Motion.** None. RemoteViews cannot animate a figure, and a widget that moves on every glance is noise.
- **Dynamic colour.** Not used: it stays the app's own palette, as the other widgets decided. Tier 1 is met by light
  and dark palettes and the system radius.
- **Accessibility.**
  - One content description for the body, e.g. "Spent today ₹1,240, ₹760 left of ₹2,000". The bars are described as
    "Over on 2 days this week".
  - The `+` is 48dp and labelled "Add a spend".
  - The figure auto-sizes and the note ellipsizes. 200% font is a phone check in the QA list.

## Taps

- The body opens Transactions filtered to today, which lists the spends that make up the number (Apple: "opens your
  app at the right location"). If that filter is not reachable by deep link on Android, open Home; check at
  implementation.
- The `+` opens the add sheet on Spent (`add`, the existing launch action). There is no other button: Quick add
  already exists for anyone who wants the full row.

## Privacy

This reuses the one rule set in `WidgetPrivacy`, in its order: no data, disconnected, flags unknown, Hide balance,
stale. With Hide balance on, no figure and no bars are drawn, because bar heights leak amounts. The store is a new
encrypted `SectionStore` (Keystore alias `widget_today_key`) with codec version `t1`. It is wiped by `onDisabled`, by
Disconnect and on an account change, like the others. Nothing numeric travels in an intent.

## Checked against the default

The big figure over a small caption is the stock dashboard hero. It is kept because a widget is the one place where it
is the platform's own advice: a small widget shows "a single piece of information", as Weather shows a temperature.
What makes it Trace's is spent elsewhere:

- the allowance line, which ties the number to the plan;
- the app's own neutral palette, with red only for over;
- the app's own words.

Removed in review:

- an Add button on 2x1, where it crowded the figure;
- a "Trace" wordmark, which the brand rule says is not needed;
- a month progress bar, which repeats Plan and is not today's job.

## Decisions for the owner

1. **Go** for this design, with defaults at 2x1, resizable to 4x2.
2. **Background refresh** as above: after SMS capture, at midnight and hourly while placed. It costs about 24
   requests a day per placed widget.
3. **Old Left today store and presenter:** delete them in this work. This widget shows "left today" as its note, so a
   separate Left today widget is not needed.

## Build outline (after go)

- Kotlin: `TodayWidgetProvider`, `TodaySnapshot` (`t1`), `TodayPresenter` (pure, unit tested), `WidgetRefresh`
  (overview fetch, the outcomes above), WorkManager jobs, four layouts and a preview layout,
  `today_widget_info.xml`.
- Dart: `widget_sync.dart` writes the today snapshot from the overview it already loads; Pigeon `updateToday`.
- Capture: after a sync that created rows, enqueue the refresh.
- Tests: presenter states (every row of the words table), bar scaling, layout class check
  (`widget_layouts_test.dart`), colours check, and QA matrix rows for sizes, dark mode, 200% font, midnight and SMS.
- Docs: `apps/mobile/docs/widgets.md`, the widget `CLAUDE.md`, `docs/features.md` and `docs/progress.md`.

## Mockup

Sizes in light and dark and every state of the 2x1, drawn with the app's tokens:
[Spent today widget canvas](https://claude.ai/artifact/DQ3PQbGZYxtLNccdYCaA5G) (private to the owner).
