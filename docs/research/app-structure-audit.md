# App structure audit (web and Android)

Date: 2026-12-13. Scope: information architecture, navigation, Overview, Settings and progressive disclosure, on the web app (`apps/web`) and the Android app (`apps/mobile`). Read-only audit of `develop` at `53a93e3`; nothing here is decided. A change to the navigation needs the owner's go and an ADR, because design.md section 7 and the "mobile reproduces the old Flutter app" rule both say otherwise today.

The owner's complaint: "a lot of features are there, all clustered, making it bad". The audit agrees. The features are fine; the problem is that each one was given its own door on Overview and its own card in Settings as it shipped, so the app now has several answers to the same question and no clear home for each answer.

---

## 1. Current-state map

### Web (`apps/web/src/routes/_app/`, `components/navigation/nav-items.ts`)

```
Sidebar (1024 px and up)                       Bottom tab bar (under 1024 px)
  [New entry]                                    Overview | Transactions (review badge) | Accounts  [+]
  Money:  Overview, Transactions, Accounts       (Review, Plan, Recurring, Weekly review, Categories,
  Tools:  Review (count), Plan                    Settings: no tab; reached from Overview or the avatar)
  Admin:  Overview, App controls, Users,
          Activity              (admins only)
  Footer: user menu = Settings, Admin, Theme (3), Sign out

/overview        Overview ("Hi, name")
/transactions    Transactions (?open= side panel)
/accounts        Accounts; /accounts/:id account detail
/review          Review (Needs review | Couldn't match)
/plan            Plan (Left to spend, split, budgets)
/recurring       Bills and recurring      (no nav item)
/weekly-review   Weekly review            (no nav item)
/categories      Categories               (no nav item)
/settings        Settings
/admin/*         Admin overview, controls, users, activity
```

**Overview** (`features/overview/components/overview-page.tsx:66-111`), top to bottom, left column then right:

1. Page header "Hi, name" / "Here's where your money stands."
2. Spending hero: Week/Month switch, comparison, day bars, Came in, A usual day, Balance (`overview-hero.tsx`)
3. Left to spend card, or Spend limit card, or both (Left to spend + weekly limit), or the limit card with a "your daily limit is used instead" note (`overview-plan-cards.tsx:21-44`)
4. Due this week (only when something is due) (`due-this-week-card.tsx:26`)
5. "N payments to review" door (only when N > 0) (`overview-page.tsx:80`)
6. Weekly review door (always) (`:81`)
7. Accounts strip (`:85`)
8. "Your plan": five tiles: Budgets, Lent and borrowed (Coming soon), Goals (Coming soon), Bills and recurring, All of Plan (`:87-98`)
9. Latest transactions (right column)
10. Spending by category (right column)

Count: 10 sections, up to 11 cards, 5 of them tiles; 14 tappable blocks before you reach the latest transactions on a phone.

**Plan** (`features/plan/components/plan-page.tsx`, `plan-summary.tsx`, `plan-budgets.tsx`): header with Add budget; month bar; Left to spend hero or invitation; month-end card (first week); links: Bills and recurring, Goals (Coming soon), Lent and borrowed (Coming soon) (`plan-links.tsx:13-21`); split card or "Split your pay" row; Budgets (grouped by bucket when split is on).

**Accounts** (`features/accounts/components/accounts-page.tsx:63-127`): header with Add account; net worth hero + stats; tabs All / Credit cards / Banks and more; What you own; What you owe; "Lent and borrowed, Coming soon" row (`:124`, a toast); Archived. Detail page `/accounts/:id`.

**Transactions**: header, filters, list, side panel. No link to Review on the page itself (the badge is on the tab only).

**Settings** (`features/settings/components/settings-page.tsx:29-94`), 10 blocks: profile card; verify email notice; Currency and region; Plan (take-home, split, Edit plan); Spend limits; Categories link; Appearance (theme, also in the user menu); Admin link (admins); Sign out; Delete account.

**Entry points (web)**

| Destination | Ways in | Where |
|---|---|---|
| Review | 3 | sidebar Tools (desktop only), Overview door (only when N > 0), tab badge points at Transactions but Transactions has no link |
| Plan | 5 | sidebar Tools (desktop only), Overview Budgets tile, Lent tile, Goals tile, All of Plan tile (four tiles, one destination); weekly review "budgets near limit" |
| Budgets | 2 | inside Plan; Overview tile |
| Recurring | 3 | Overview tile, Due this week "See all", Plan link. No nav item |
| Credit cards | 1 | a filter tab on Accounts (no card screen) |
| Weekly review | 1 | Overview door. No nav item |
| Categories | 4 | Settings link, category grid in New entry, recurring picker, split card |
| Settings | 2 | user menu, verify-email result |
| Plan settings | 3 | Settings > Plan, Plan invitation, breakdown dialog Edit |

### Android (`apps/mobile/lib/router.dart`, `shared/app_shell.dart`)

```
Tabs (glass capsule, rail at 600+):  Overview (/home) | Transactions (/activity, review badge) | Accounts  [+ New entry]
Avatar on every tab: Profile (/settings)

Pushed over the tabs:
  /review                 Review
  /weekly-review          Weekly review
  /plan                   Plan
    /plan/budgets         Budgets (its own screen, month swipe)
    /plan/recurring       Bills and recurring
    /plan/credit-cards    Credit cards; /plan/credit-cards/:id card detail
  /settings               Profile
    rationale/:channel, bank-apps, senders, categories, battery, check, unmatched
```

**Overview** (`features/home/home_screen.dart:103-283`), top to bottom on a phone:

1. Reconnect card (when the session needs it) and Update available row (`:301-303`)
2. Spending hero (week or month, scrub bars, hide toggle, tap opens a month sheet)
3. Payments to review card (N > 0) (`:133-139`)
4. Left to spend card, or Spend limit card, or both, or limit card with note (`:143-171`)
5. Due this week (when due) (`:172-185`)
6. Finish setup checklist, 5 steps (until done or hidden) (`:187-188`, `:536-600`)
7. Battery warning (after the checklist) (`:191-202`)
8. Accounts cards row (`:203-206`)
9. Your plan: Budgets, All of Plan ("Accounts, budgets and cards") (`:207-208`, `:442-473`)
10. Weekly review row (`:210`)
11. Latest transactions (`:213-255`)
12. Spending by category (`:256-262`)
13. Capture status row, or "Turn on capture" card (`:263-283`)

Count: 13 sections; a first-run user with capture can see 11 at once.

**Plan** (`features/plan/plan_screen.dart:130-198`): month bar; Left to spend hero or invite; month-end card; split card or invite row; budgets by bucket; then a "Money" group of tiles: **Accounts** (the same as the tab), **Budgets** (a second budgets screen), Credit cards, Bills and recurring (`:65-99`).

**Transactions** (`features/activity/activity_screen.dart:258-320`): review nudge (N > 0), search, dates, All / Spent / Income / Moved, account and category pills, a Captures pill (capture log).

**Accounts**: net worth hero; "Wallet" pager with detail; What you own; What you owe; Change the order; Archived.

**Profile** (`features/settings/settings_screen.dart:205-476`), 10 groups and about 34 rows on a capture phone:

| Group | Rows |
|---|---|
| Header | avatar, name, email, net worth, accounts (+ Sign in again when needed) |
| Capture | Bank SMS, Bank-app notifications, Bank apps, Extra SMS senders, Unmatched messages, Check capture, Keep capture running (7) |
| Alerts | Alerts on this phone (1) |
| Appearance | Match system, Light, Dark (3) |
| Plan | Take-home pay, Needs wants savings, Accounts that count as savings (3) |
| Preferences | Currency, Time zone, Week starts on, Daily limit, Weekly limit, Categories (6) |
| Privacy | Lock the app, Ask again, Lock now, Hide balance on open, Cover in recent apps (up to 5) |
| Account | Verify email, Name, Email, Server, Delete account (4-5) |
| About | Check for updates, Privacy policy, Terms (3; + Design system in debug) |
| Sign out | 1, then the version line |

**Entry points (Android)**

| Destination | Ways in |
|---|---|
| Review | Overview card, Transactions nudge (both only when N > 0) |
| Plan | Overview "All of Plan" tile only |
| Budgets | Overview Budgets tile, Plan hero tap, Plan invite, split card, Plan Budgets tile, widget (`app.dart:155`): 6, to two different budget screens |
| Recurring | Due this week card, Plan tile |
| Credit cards | Plan tile only (not from Accounts, where the cards live) |
| Weekly review | Overview row only |
| Categories | Profile > Preferences |
| Profile | avatar |

---

## 2. Problems, ranked by user impact

Each has evidence and a fix. "Both" means web and Android.

### P1. Five answers to "how much can I spend?" (both, high)

Daily limit, weekly limit, Left to spend (with a per-day figure), budgets, and the needs / wants / savings split all answer the same question, live in three places, and override each other in rules the person cannot see.

- Overview shows a Left to spend card, a Spend limit card, both, or the limit card with a note saying "Your daily limit is used here instead of your plan" (`overview-plan-cards.tsx:21-44`, `home_screen.dart:143-171`). Four layouts for one slot.
- The limits are set in Settings (web `spend-limits-section.tsx`; Android Profile > Preferences, `preference_rows.dart:158-177`), the plan in Settings > Plan *and* on Plan, budgets on Plan.
- ADR 0036 lists "merge the daily limit card" as still open.

**Fix:** one concept, **Left to spend**, owned by Plan. Its per-day figure is the daily answer. A daily limit becomes an optional "Set my own daily amount" inside Plan setup (it already wins over the worked-out figure, so this is a move, not a behaviour change). Retire the weekly limit, or show it only on Weekly recap. Budgets stay as caps inside the split buckets on Plan. Overview shows one card, never two.

### P2. Plan is a destination with no door (both, high)

Plan is where Left to spend, the split, budgets and bills live, yet it is not a tab on either phone layout. On the web bottom bar it is missing entirely (`bottom-tab-bar.tsx`, comment: "Review and Plan are reached from Overview"); on desktop it sits under "Tools" (`app-sidebar.tsx:81`). On Android the only way in is the "All of Plan" tile far down Overview (`home_screen.dart:466-472`). To make up for that, Overview grew five plan tiles on the web, four of which go to the same `/plan` page (`overview-page.tsx:92-96`).

**Fix:** make Plan the third tab on both platforms. Delete the Your plan tiles from Overview.

### P3. Overview is a feed of every feature (both, high)

10 sections on the web, 13 on Android (counts in section 1). A home screen should answer "am I OK today, and does anything need me?". Most of what is there today answers other questions:

| Section | Earns a place on Home? | Where it goes |
|---|---|---|
| Spending hero | Partly: keep as the secondary figure | Home hero (merged with Left to spend) |
| Left to spend / Spend limit | Yes: the daily answer | Home hero |
| Payments to review | Yes, when N > 0 | Home "Needs you" list |
| Due this week | Yes, when due | Home "Needs you" list |
| Finish setup checklist | Yes, until done, but as one row | Home "Needs you" list (opens a sheet) |
| Battery warning, capture status, Turn on capture | Only when broken | "Needs you" when broken; status lives in Settings > Capture |
| Reconnect, Update available | Yes, when true | "Needs you" (reconnect) / Settings > About (update), with the existing one-time toast |
| Accounts strip | No: it is the Accounts tab | Accounts |
| Your plan tiles | No: Plan becomes a tab | removed |
| Weekly review door | Not every day | Home "Needs you" on the first day of the week; always in Plan |
| Latest transactions | Yes, short (3 to 5) | Home |
| Spending by category | No: an insight, not a daily answer | Plan (and Weekly recap) |

### P4. Dead ends and "Coming soon" doors (web, high for trust)

- Overview tiles "Lent and borrowed" and "Goals" say Coming soon yet link to `/plan`, which has neither (`overview-page.tsx:93-94`). A tap lands somewhere unrelated.
- Plan lists Goals and Lent and borrowed as disabled rows (`plan-links.tsx:13-21`).
- Accounts has a "Lent and borrowed" row that only toasts (`accounts-page.tsx:124`, `coming-soon-row.tsx`).
- Nav description for Plan promises "Budgets, goals and bills" (`nav-items.ts:21`, `overview-page.tsx:96`); goals do not exist.
- Android already removed these (feature-map: "Features that need an endpoint Trace does not have yet were removed, not faked"), so the platforms disagree.

**Fix:** remove every Coming soon door on the web, as Android did. Add a feature's door the day it ships. ADR 0024's "Coming soon until those land" consequence should be amended.

### P5. Duplicate screens on Android (Android, high)

- Two budget screens: budgets by bucket on Plan (`plan_screen.dart:160`) and `/plan/budgets` (`budgets_screen.dart`), reached by six links. Which one is "Budgets"?
- Plan's tile grid includes **Accounts**, which is also a tab (`plan_screen.dart:66-73`), and Overview's tile says "All of Plan: Accounts, budgets and cards" (`home_screen.dart:469-470`) although Accounts moved to a tab (router comment, `router.dart:77`).

**Fix:** one budgets list, on Plan (month bar already there). Keep `/plan/budgets` as a redirect for the widget (`app.dart:155`). Drop the Accounts tile and fix the copy.

### P6. Credit cards live in two homes (both, medium)

On Android, cards are accounts (Accounts tab, What you owe) but the card summary and card detail are under Plan (`/plan/credit-cards`), and nothing on Accounts links to them. On the web there is no card screen; cards are a filter tab on Accounts. Credit lines (ADR 0028) make the card a property of the account.

**Fix:** credit cards belong to Accounts on both. Android: the "What you owe" group header opens the cards summary; a card row opens card detail; move the route to `/accounts/cards` with a redirect from `/plan/credit-cards`. Web: keep the Credit cards filter, add the "owed, due, limit used" summary above it when the filter is on.

### P7. Review is hard to find, and the word "review" means two things (both, medium)

- On the web phone layout the badge sits on Transactions, but Transactions has no Review link; the only door is the Overview card when N > 0 (`bottom-tab-bar.tsx:39`, no match for review in `transactions-page.tsx`). Android has a nudge on Transactions (`activity_screen.dart:265`), the web does not.
- "Review" (inbox of captured payments) and "Weekly review" (a report) are different things with the same word. Android's Transactions also has a "Captures" pill (capture log) next to it, and Overview links the same log as "Capture log".

**Fix:** Review lives in Transactions on both: a "N to review" banner at the top of Transactions (web gets Android's nudge), badge stays on the tab. Rename Weekly review to **Weekly recap** (or "Your week") so "Review" means only the inbox. Move the capture log to Settings > Capture (it is a diagnostic, not a transaction view).

### P8. Settings sprawl (both, medium)

Android Profile: 10 groups, about 34 rows. Web Settings: 10 blocks. Problems:

- Money decisions in Settings: Plan (take-home, split, savings accounts) and spend limits. These are what Plan works out from; they belong on Plan.
- Capture takes 7 rows plus Alerts, at the top, although it is set once.
- Appearance is three rows on Android and duplicated in the web user menu and Settings.
- "Server" (`settings_screen.dart:426`) is a developer row in the person's account group.
- Privacy has "Ask again" and "Lock now" as top-level rows under Lock the app.
- Web: Admin is in the sidebar (4 items), the user menu, and Settings: three doors to an area one person uses.

**Fix:** see section 3.5. Target 6 groups, about 16 rows on Android; 6 blocks on the web.

### P9. Names differ across platforms and inside one platform (both, medium)

| Concept | Web | Android | Code | Pick |
|---|---|---|---|---|
| Home tab | Overview | Overview | `/home`, `features/home` | **Home** |
| Transactions tab | Transactions | Transactions | `/activity`, `features/activity` | **Transactions** |
| Settings | Settings | Profile (title), avatar | `/settings` | **Settings** |
| Account list section | "Your wallet is empty" | "Wallet" pager header | | **Accounts** ("Cards" for the pager if kept) |
| Bills | Bills and recurring | Bills and recurring | `/recurring`, `/plan/recurring` | **Bills** (subtitle "and other repeating payments") |
| Weekly report | Weekly review | Weekly review | | **Weekly recap** |
| Captured inbox | Review | Review | | **Review** |
| Spend cap | Spend limit / Daily limit | Daily limit / Weekly limit | | folded into **Left to spend** |
| Plan group label | "Tools" (sidebar) | "Money" (Plan tiles) | | none: flat list |

### P10. Desktop sidebar groups say little (web, low)

"Money" (Overview, Transactions, Accounts) and "Tools" (Review, Plan) are not real categories; Plan is not a tool, Review is part of Transactions. Admin adds a third group of four items.

**Fix:** a flat list of four (Home, Transactions, Plan, Accounts), New entry on top, user menu at the foot with Settings and Admin. Admin's own sub-navigation already exists inside `/admin` (`admin-nav.tsx`).

### P11. Doc drift (low)

- `apps/mobile/docs/design-system.md:175` says the rail has "the same five tabs"; there are three.
- `docs/guidelines/design.md:101` mentions an Alerts bell on every tab root; the large title scaffold has none.
- `design.md:114` names `components/navigation/tabs.ts` for mobile; tabs are defined in `app_shell.dart:35-37`.

Fix with the navigation change.

---

## 3. Target structure

### 3.1 Principles

1. **One home per concept.** Every feature has exactly one place it lives; other screens may link to it, never copy it.
2. **Tabs are for places you go daily or weekly.** Things you set once go in Settings; things that only matter sometimes appear when they matter.
3. **Home answers today.** One hero, a short "Needs you" list that is often empty, and the latest payments.
4. **Same names, same places, both platforms.**
5. **No door before the room exists.**

### 3.2 Tabs and sidebar

Four tabs plus New entry on both platforms. Settings from the avatar (phone) or user menu (desktop), as now.

| Tab | Owns | Today's pieces it absorbs |
|---|---|---|
| **Home** | Today: Left to spend, what needs you, latest payments | Overview, minus the tiles, strip and insights |
| **Transactions** | Every payment, and the inbox of captured ones | Transactions, Review (banner + route), New entry |
| **Plan** | The month: Left to spend in full, split, budgets, bills, month-end, weekly recap, spending by category | Plan, Budgets (one list), Bills, Weekly recap, spend limits and plan settings from Settings |
| **Accounts** | What you own and owe: banks, cards, cash, wallets, credit lines, net worth | Accounts, Credit cards (from Plan) |
| Settings (avatar) | You and the app | Profile / Settings, Capture setup, Categories, Admin link |

Why four tabs and not the five in the brief (Home, Money, Plan, Activity, You): Settings is visited rarely and the avatar already reaches it on every tab, so it does not earn a tab (YNAB took Help out of its bar for the same reason). "Money" and "Activity" are vaguer than "Accounts" and "Transactions", which people already know (design writing rule: name things by what users understand). Four tabs plus the round button fit the 420-wide capsule.

How this compares:

- **Copilot**: Dashboard is home, with Upcoming and Budgets sections that link out to separate Recurring and Categories tabs; tabs: Dashboard, Transactions, Accounts, Categories (budgets), Recurring, plus Investments and Goals, and you can reorder them. [help.copilot.money/en/articles/6045480](https://help.copilot.money/en/articles/6045480-dashboard-tab-overview), [9to5mac 2025](https://9to5mac.com/2025/06/26/copilot-money-is-the-budgeting-app-youve-been-looking-for/)
- **Monarch**: five bottom tabs by default "for a more focused view", everything else in a side menu; Plan was brought back into the main five; users can edit which items show. [monarch.com/blog/new-mobile-navigation](https://www.monarch.com/blog/new-mobile-navigation), [monarchmoney.com/whats-new/new-plan-layout-ipad-app](https://www.monarchmoney.com/whats-new/new-plan-layout-ipad-app)
- **YNAB**: Home, Plan, Spending, Accounts, Reflect; Help removed from the bar; Add transaction on Home, Plan and Accounts. [support.ynab.com: Spaces in the mobile app](https://support.ynab.com/en_us/spaces-in-the-mobile-app-S1iIZQoqgg.md)
- **CRED**: the "Charcoal" redesign rebuilt the bottom bar around frequent actions and personalised the home page by use. [analyticsindiamag.com](https://analyticsindiamag.com/cred-gets-a-new-design-upgrade-with-charcoal/)
- **Jupiter**: users complained that the redesigned home "is looking like an ads page" and asked for a focused nav (one suggestion: Home | Money | Budget | Payments | Card). Community threads, not official specs. [community.jupiter.money/t/jupiter-homepage-is-looking-like-an-ads-page/36723](https://community.jupiter.money/t/jupiter-homepage-is-looking-like-an-ads-page/36723), [community.jupiter.money/t/replace-the-pro-help-button-from-the-bottom-navigation-bar/39447](https://community.jupiter.money/t/replace-the-pro-help-button-from-the-bottom-navigation-bar/39447)
- Fi was not researched in this pass (no current source found quickly).

The common pattern: Home, Transactions and Accounts are always tabs, and the planning space (YNAB Plan, Monarch Plan, Copilot Categories) is a tab, not a door on the home screen. Trace is the outlier in hiding its plan.

### 3.3 Home composition

One hero, one list that is often empty, one short feed. Nothing else.

```
Hero          Left to spend today: ₹640          (plan exists)
              ₹18,200 left this month · 17 days
              Spent this week ₹3,120, ▲ 12% on last week   [Week | Month]
              (no plan: the spending hero as today, with a quiet "Plan your month" link)

Needs you     (only rows that are true; hidden when empty)
              4 payments to review               > Transactions/Review
              2 bills due this week               > Plan/Bills (Add, Skip inline on wide)
              Finish setup, 3 of 5                > sheet with the checklist
              Capture is paused: fix              > Settings/Capture
              Sign in again                       > sign in
              Your week is ready (first day)      > Plan/Weekly recap

Latest        5 latest transactions               See all > Transactions
```

Removed from Home: accounts strip (Accounts tab), Your plan tiles (Plan tab), Weekly review door (Needs you on one day, Plan always), spending by category (Plan), capture status row (Settings > Capture), Update available row (Settings > About plus the one-time toast; keep a Needs you row only for a forced update). The "Balance" figure in the hero moves to Accounts (net worth hero) to keep the hero about spending.

Count: 3 sections, 1 to 3 cards on a normal day (hero, maybe one Needs you row, latest).

### 3.4 What each area contains

**Plan** (month bar at top; gear opens Plan setup)
1. Left to spend hero with "How this is worked out"
2. Month-end card (first week only)
3. Split card (or "Split your pay" invite when take-home is set)
4. Budgets, grouped by bucket (the only budgets list; Add budget in header)
5. Bills: due now and next 3 coming up, "All bills" opens the bills screen
6. Look back: Weekly recap, Spending by category (later: Trends, ADR 0036 v2)

Plan setup sheet (existing `plan-setup-*` / `plan_setup_sheet.dart`) gains: take-home, split, savings accounts (already there), plus "My own daily amount" (the old daily limit). Remove the Plan group from Settings and the Spend limits section.

**Transactions**: review banner (N > 0) opening Review; search; filters; list. Review keeps its route and screen; its door is here and on Home.

**Accounts**: net worth hero (now carries Balance); What you own; What you owe with the cards summary (owed, due, limit used; credit lines counted once); account and card detail; Archived; Change the order. No Lent and borrowed row until it exists.

### 3.5 Settings

| Group | Android rows | Web |
|---|---|---|
| Account | Name, Email (+ Verify), Delete account (at the end of the page, kept destructive) | profile card, verify notice, Delete account section |
| Bank messages (capture phones only) | one row "Bank messages: On, 2 apps" opening a Capture screen with today's 7 rows, Alerts on this phone, capture status and the capture log | none |
| Preferences | Currency, Time zone, Week starts on, Appearance (one row opening a picker) | Currency and region, Appearance |
| Categories | Categories | Categories |
| Privacy | Lock the app (Ask again and Lock now inside it), Hide balance on open, Cover in recent apps | none |
| About | Check for updates, Privacy policy, Terms, version; Server only in debug builds | Admin link (admins only), legal links |
| | Sign out | Sign out |

Android: 6 groups, about 16 rows (from 10 groups, about 34). Web: 6 blocks (from 10). Theme stays in the web user menu as a shortcut; the Settings copy is the canonical one. Admin leaves the sidebar.

### 3.6 Merge, remove, rename

| Action | What |
|---|---|
| Merge | Daily limit into Left to spend (Plan setup "My own daily amount"); weekly limit removed or shown only on Weekly recap (owner's call) |
| Merge | Android `/plan/budgets` into Plan's budgets list (redirect kept) |
| Merge | Credit cards into Accounts (Android route moves to `/accounts/cards`, redirect from `/plan/credit-cards`) |
| Merge | Review's door into Transactions (banner on both platforms) |
| Merge | Capture status, capture log, unmatched messages into Settings > Bank messages |
| Move | Plan settings and spend limits from Settings to Plan |
| Move | Spending by category and Weekly recap from Home to Plan |
| Remove | Every Coming soon door on the web (Overview x2, Plan x2, Accounts x1) |
| Remove | Accounts tile on Android Plan; Your plan tiles on Home; accounts strip on Home |
| Remove | Admin group in the web sidebar (kept in user menu and Settings) |
| Rename | Overview to **Home**; Profile to **Settings**; Weekly review to **Weekly recap**; Bills and recurring to **Bills**; "Wallet" to **Accounts** (or "Cards" for the pager) |

### 3.7 Sketches

**Phone (Android and web under 1024 px), Home**

```
┌──────────────────────────────────┐
│ Hi, Amit                     (A) │  avatar = Settings
│                                  │
│ ╭──────────────────────────────╮ │
│ │ Left to spend today          │ │
│ │ ₹640                         │ │
│ │ ₹18,200 left this month      │ │
│ │ ───────────────────────────  │ │
│ │ Spent this week ₹3,120  ▲12% │ │
│ │ ▁▃▂▅▁▇▂      [Week | Month]  │ │
│ ╰──────────────────────────────╯ │
│                                  │
│ Needs you                        │
│ ┌──────────────────────────────┐ │
│ │ ● 4 payments to review     › │ │
│ │ ● 2 bills due this week    › │ │
│ └──────────────────────────────┘ │
│                                  │
│ Latest                  See all  │
│  Swiggy         Food    −₹349    │
│  Salary         Income +₹82,000  │
│  Uber           Travel  −₹212    │
│                                  │
│ ╭────────────────────────────╮ ⊕ │
│ │ Home  Transactions Plan Accts│  │
│ ╰────────────────────────────╯   │
└──────────────────────────────────┘
```

**Phone, Plan**

```
┌──────────────────────────────────┐
│ Plan                       ⚙ (A) │  ⚙ = Plan setup
│ ‹       December 2026          › │
│ ╭──────────────────────────────╮ │
│ │ Left to spend  ₹18,200       │ │
│ │ About ₹640 a day · good      │ │
│ │ How this is worked out     › │ │
│ ╰──────────────────────────────╯ │
│ Needs 52%  Wants 31%  Saved 17%  │  split card
│ Budgets                 + Add    │
│  Needs: Rent ▓▓▓▓▓▓▓▓ Groceries ▓▓▓░ │
│  Wants: Food out ▓▓▓▓▓░          │
│ Bills                  All bills │
│  Netflix · Fri   Rent · 1 Jan    │
│ Look back                        │
│  Weekly recap ›  By category ›   │
└──────────────────────────────────┘
```

**Web, 1024 px and up**

```
┌───────────────┬────────────────────────────────────────────────────────┐
│ Trace         │ Hi, Amit                                               │
│ [+ New entry] │                                                        │
│               │ ┌──────────────────────────────┐ ┌───────────────────┐ │
│ ◉ Home        │ │ Left to spend today  ₹640    │ │ Needs you         │ │
│ ○ Transactions│ │ ₹18,200 left this month      │ │ 4 to review     › │ │
│   (4)         │ │ Spent this week ₹3,120 ▲12%  │ │ 2 bills due     › │ │
│ ○ Plan        │ │ ▁▃▂▅▁▇▂       [Week|Month]   │ └───────────────────┘ │
│ ○ Accounts    │ └──────────────────────────────┘ ┌───────────────────┐ │
│               │                                  │ Latest    See all │ │
│               │                                  │ Swiggy     −₹349  │ │
│               │                                  │ Salary  +₹82,000  │ │
│               │                                  │ Uber       −₹212  │ │
│ (A) Amit    ⌄ │                                  └───────────────────┘ │
│  Settings     │                                                        │
│  Admin        │                                                        │
│  Theme        │                                                        │
│  Sign out     │                                                        │
└───────────────┴────────────────────────────────────────────────────────┘
```

---

## 4. Progressive disclosure

| Thing | Today | Target |
|---|---|---|
| Capture setup checklist (Android) | a 5-row group on Home until done or hidden (`home_screen.dart:574-598`) | one "Finish setup, 3 of 5" row in Needs you, opening a sheet with the steps; gone when done |
| Battery, capture permission, Turn on capture | three separate Home blocks | one Needs you row only when capture is broken or off after setup; normal status in Settings > Bank messages |
| Credit line fields | "Shares its limit" only when a same-bank card exists (good) | keep; also show "Bill together" only once sharing is on, and the cards summary only when there is at least one card |
| Split | invite row on Plan when take-home is set (good) | keep; never on Home |
| Month-end card | first week only (good) | keep, on Plan only |
| Counts as savings | account form field | show only for savings and investment types |
| Admin | sidebar group, user menu, Settings | user menu and Settings > About only |
| Weekly recap | permanent Home door | Needs you on the first day of the person's week, then Plan |
| Coming soon features | 5 web doors | nothing until shipped |
| Server row, Design system | Server in Account group | debug builds only |

---

## 5. Phased migration

Each phase ships on web and Android together (one release), with design.md section 7, `apps/mobile/docs/design-system.md`, `feature-map.md`, `docs/features.md` and `docs/progress.md` updated in the same commit. Phase 1 needs an ADR ("Navigation: four tabs, one home per concept") superseding design.md section 7, and the owner's sign-off, because it departs from "mobile reproduces the old Flutter app's screens and flows".

| Phase | Change | Clarity win | Effort | Risks |
|---|---|---|---|---|
| **0. Clean-up** | Remove all Coming soon doors on the web; fix "All of Plan" copy and drop the Accounts tile on Android Plan; fix nav descriptions ("goals"); add the review banner to web Transactions; doc drift (P11) | Removes dead ends and false promises at once | S | ADR 0024 consequence needs an amendment line |
| **1. Plan as a tab** | Four tabs on both (Home, Transactions, Plan, Accounts); flat web sidebar; Admin out of the sidebar; delete Your plan tiles and the weekly review door from Home; rename Overview to Home and Profile to Settings | Biggest win: every planning feature gets one obvious place; Home loses 6 to 7 blocks | M | Android `StatefulShellRoute` branch for `/plan` (pushed routes `/plan/*` become tab sub-routes; keep paths so the widget and deep links still work); tests that count tabs (`adaptive_test.dart`, `wide_screens_test.dart`); web `nav-items.ts` already drives both bars |
| **2. Calm Home** | Hero merges Left to spend with the spending figure; Needs you list (review, bills, setup, capture, reconnect, weekly recap day); accounts strip and spending by category move off Home; Balance moves to Accounts | Home answers "today" in one glance | M | Widgets read Home data (`core/widget sync`): keep the provider, change only the screen; skeleton and error states per card (states.md 3) must be redone for the new hero |
| **3. Settings and Plan setup** | Plan group and spend limits move to Plan setup; Android Settings to 6 groups with a Bank messages screen; capture log and unmatched move there; Server to debug | Settings drops from about 34 rows to about 16 | M | Capture rows are gated by `platformCapabilities` and router `_phoneCanOpen`: keep the `/settings/*` paths; reauth flows that land on Settings |
| **4. Concept merges** | Daily limit becomes "My own daily amount" in Plan setup (API fields unchanged); weekly limit decision; one budgets list (redirect `/plan/budgets`); credit cards into Accounts (redirect `/plan/credit-cards`); rename Weekly review to Weekly recap, Bills and recurring to Bills | One answer to "how much can I spend?", one home for cards | L | Needs an ADR amending 0029 and 0036 (the open "merge the daily limit card" question is answered here); Overview API `limits` stays for older app builds until they update; widget deep link `app.dart:155` |

Order rationale: phase 0 is free and visible; phase 1 is the structural fix the rest depends on (once Plan is a tab, Home can lose its doors); phases 2 and 3 are independent and can swap; phase 4 changes concepts and wants the owner's answers on the weekly limit and naming first.

### Decisions for the owner

1. Four tabs (Home, Transactions, Plan, Accounts) with Settings on the avatar, or five with Settings as a tab?
2. Keep "Transactions" and "Accounts", or the brief's "Activity" and "Money"? This audit recommends the plain names.
3. Weekly limit: remove, or keep only on Weekly recap?
4. "Weekly recap" or "Your week" as the new name for Weekly review?
5. Accept the departure from "mobile reproduces the old Flutter app's navigation" (needs an ADR)?
