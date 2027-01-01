# 0037. Navigation: four tabs, one home per concept

- Status: Accepted (2026-12-13, owner approved wave 2 items 1–8: four tabs, plain names, "Weekly recap", Alerts deleted, nav ADR; condition: no screen may break)
- Date: 2026-12-13
- Supersedes: design.md section 7 ("three tabs") and, for navigation only, the rule that the Android app reproduces the old Flutter app's flows

## Context

Trace grew one feature at a time and every feature found a door somewhere: Plan had no tab and was reached from Overview tiles, a web "Tools" group or Android Plan tiles; budgets, bills, credit cards and the weekly review each had two or three entry points; the web sidebar's "Money" and "Tools" groups said little; Overview carried 10 to 13 sections. The audit with evidence, competitor notes (Copilot, Monarch, YNAB, Jupiter) and the phased plan is [docs/research/app-structure-audit.md](../research/app-structure-audit.md).

## Decision

- **Four tabs plus New entry, on web and Android:** Home, Transactions, Plan, Accounts. Settings opens from the avatar (phone and narrow web) or the user menu (desktop sidebar). Four tabs and the round New entry button fit the 420-wide capsule.
- **One home per concept.** Home answers today (Left to spend, what needs you, latest payments). Transactions owns every payment and the Review inbox (banner plus `/review`). Plan owns the month: Left to spend in full, the split, budgets, bills, month-end and the weekly recap. Accounts owns what you have and owe, including credit cards. Other screens may link to a concept's home; they never copy it.
- **Plain names, the same on both platforms:** Overview becomes Home, Profile becomes Settings, Weekly review becomes Weekly recap, Bills and recurring becomes Bills, the Wallet header becomes Accounts.
- **Web sidebar is a flat list** (New entry, then the four), with the user menu at the foot holding Settings and, for admins, Admin. No "Money" or "Tools" groups. Under 1024 px the same four items drive the bottom bar.
- **Android:** Plan becomes a `StatefulShellRoute` branch. Every existing path keeps resolving: renamed or moved screens keep their old path as a redirect (`/plan/accounts`, `/plan/budgets`, `/plan/credit-cards`, the widget deep links in `app.dart`). Back on a tab returns to Home; back on Home asks once before exit.
- **Destinations are defined once:** `components/navigation/nav-items.ts` (web) and the tab list in `lib/shared/app_shell.dart` (Android).
- **Safety net is the gate:** the route table tests (web `app/routes.test.ts`, Android `route_table_test.dart`), the route smoke tests and the Android screen goldens must stay green; only intended screens change, and every old path resolves or redirects.

## Consequences

- Plan gets one obvious place; Home can drop its Plan tiles, weekly review door and other doors (wave 2.5).
- Tab-counting tests and goldens change once, deliberately; any other golden change is a regression.
- Old app builds and bookmarks keep working through redirects; API paths do not change.
- design.md section 7, `apps/mobile/docs/design-system.md`, `feature-map.md`, `docs/features.md` and `docs/progress.md` change with the navigation commit.
- Settings consolidation (6 groups, a Bank messages screen) and the concept merges (one budgets list, cards inside Accounts, daily limit inside Left to spend) follow in waves 2.5 and 2.7 under this ADR.

## Amendment (2026-12-14): sidebar groups, Admin group, command palette

The owner approved the "direction B" shell. On web only (Android and the phone bottom bar are unchanged: still four tabs plus New entry):

- The sidebar is no longer a flat list of four. It has groups: **Money** (Home, Transactions, Review with its count, Bills at `/recurring`), **Planning** (Plan, Trends, Weekly recap) and **Accounts** (Accounts, Credit cards). The "one home per concept" rule stands; the sidebar is a second door to pages that already exist, not a copy of them.
- **Admin group for admins only** (Dashboard, Users, Messages, Activity, App controls, Unmatched), shown when the user's role is an admin role and, once `/api/admin/me` answers, only for pages their permissions allow. The admin console's own side menu is removed; admin pages sit in the main shell with their header and actions. Permissions and the "no access" page are unchanged, and the API still checks every request.
- A **command palette** (⌘K, or the Search pill) lists every page (the same list as the sidebar) and actions: New entry, Toggle theme, Sign out. It loads on first use.
- The sidebar is a sheet under 48rem (opened from a menu button in the page header, where the bell now lives) and a rail under 64rem; the bottom bar remains on phones. The user menu still holds Settings, theme and sign out; its Admin entry stays as a second door.
- Destinations stay defined once in `components/navigation/nav-items.ts`; every existing path is kept.
- Arrangement revision (2026-12-14): the first sidebar group carries no label, and Admin is one collapsible row (a flyout menu on the rail) instead of a labelled group of six rows. Paths and permissions are unchanged.

## Amendment (2026-12-22): Home redesign groups

With the web Home redesign (docs/research/home-redesign-mockup.html) the web sidebar groups change again. Android and the phone bottom bar are unchanged.

- The sidebar matches the approved mockup exactly, in this order: the brand row (logo, Trace, collapse button); **Menu** (Home, Transactions with its review count, Plan, Accounts, Cards at `/accounts/cards`, **Budgets**, Trends); **Account** (Notifications, Settings); Upcoming bills with "See all" (to Bills); the "N payments to check" card (to Review); the sidebar ends there. Budgets is a door to the budgets list on Plan (`/plan#plan-budgets`; it is never marked current, Plan is). 2026-12-22 amendment: the Light/Dark switch and the foot avatar are gone, from the rail too. Theme and the account menu (Settings, Admin for admins, theme, sign out) live in the account button at the end of every page header, Home's included, at every width.
- **Removed from the sidebar** (owner, 2026-12-22: unwanted buttons): New entry and Search rows, the More group, and the Admin group. Where they live now: New entry in the page headers, the phone bottom bar and ⌘K; Search in Home's header and ⌘K; Review via the payments-to-check card, the Transactions badge and Home; Bills via "See all" in Upcoming bills; Weekly recap via Plan and ⌘K; **Admin pages via the account menu's Admin entry (admins only, web only, ADR 0021)** and ⌘K (admin pages still follow `/api/admin/me` permissions). The palette still lists every page, including Review, Bills, Weekly recap (group More) and, for admins, Admin.
- Destinations are still defined once in `components/navigation/nav-items.ts`; every path is kept.

## Amendment (2027-01-01): Bills in the menu, Notifications on the bell

From the usability review (owner's goal: anyone can use Trace by browsing the menus, without knowing what it does). On web only; the phone keeps its four tabs and Android is unchanged.

- **Menu** is now Home, Transactions, Plan, **Bills** (`/recurring`), Accounts, Cards, Trends. **Account** is Settings alone. Budgets leaves the sidebar because it was a second door to Plan, while Bills was a page of its own with no door in the menu.
- **Notifications** leaves the sidebar: the bell in every page header is its one door. Budgets and Notifications stay in the command palette (group More), with Review and Weekly recap.
- **Review** always has a door on Transactions: the card with the count, or one quiet line when nothing waits.
- **Weekly recap and Trends** are reached from "Look back" on Plan (the row of pills above the hero is gone).
- On the phone, Bills and Weekly recap mark the Plan tab.
- Links that offer to add something open that form: `/plan?add=budget`, `/plan?setup=weekly`, `/accounts?add=bank|cash|credit_card`, `/recurring?add=bill`. Closing the form clears the param. Every old path still resolves.
