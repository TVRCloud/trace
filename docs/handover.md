# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-14

## Current task: web redesign (direction B)

The owner asked to redo every signed-in web page ("all the UIs are bad"), get a proper dashboard, and show admin pages in the main sidebar. Approved direction: **B** in the design canvas https://claude.ai/artifact/3ZySeBw7QA6qPQRPKCnUYh (board "Direction B"). Sidebar look follows the owner's reference `~/Documents/opm/repos/oppam-webApp/components/layouts/sidebar-rail.css` and `sidebar-row.tsx` (look only, never copy code).

Owner's design feedback so far (keep to it):
- Sidebar floats (inset from the window edges, light edge, shadow), pill rows, collapses to a round-icon rail (⌘B, cookie), sheet on phones.
- No big margins: content starts right after the sidebar and runs to the right edge; capped only past 110rem, aligned left.
- No card may end in a big empty area; cards in a row have equal heights.
- Don't drop features while restyling.

## Done

- Landing and auth redesign: commits `059f7c0`, `659d968`, `bce71a0` (on develop, not shipped).
- Step 1, shell and Home: commit `2896bd3` (on develop, not shipped). Floating collapsible sidebar with groups Money, Planning, Accounts and an admin-only Admin group; admin inner menu removed; ⌘K command palette; shared page header with the bell; Home dashboard (hero, Needs you, bills next 7 days, stat tiles, mini account cards, plan card, latest transactions); hide balance on Home.

## In flight (step 2: every other page): PAUSED by the owner, nothing committed

All step-2 work is uncommitted in the working tree of develop (don't stash or discard it). State per area:
- Transactions + Review: done, checked in the owner's browser (list grouped by day, detail in a side panel, no "Pick a transaction" box).
- Admin pages: done, checked (dashboard rows, sticky-header tables, filter bar, "Jump to" removed). `design.md` scroll rule got an exception for long admin tables.
- Accounts, Credit cards, Settings, Notifications, Categories: done including the fix round (net worth card with the 1M/3M/1Y/All switch and breakdown restored, Money/Owed/Credit tiles stacked beside it; account groups as full-width rows; Settings as one column up to 48rem next to a sticky section list). The fix round is NOT yet checked in the browser.
- Plan, Trends, Weekly recap, Bills (`features/plan`, `trends`, `weekly-review`, `recurring`): the agent was STOPPED midway (it had just started on the plan files). These folders are half-done and may not typecheck. Earlier, typecheck failed on `plan-budgets.tsx` importing missing `./budget-tile` and `./split-card`, and `plan-page.tsx` missing a `label` prop. Resume by reading `git diff -- apps/web/src/features/{plan,trends,weekly-review,recurring}`, then finish the brief below with a Sonnet agent.

Brief for the stopped part (same rules as the other pages: only those folders and their routes/tests, no shared files, keep all behaviour, states, hide balance, light+dark, fluid):
- Plan: strong top hero (month, take-home, needs/wants/savings split with bars vs actual, left to spend today) on the sea-green wash like Home's plan card; then a 12-col grid with equal-height cards; budgets as a list with progress bars (near-limit first); designed empty state with a primary action; setup/edit flows unchanged.
- Trends: one main chart clearly largest; category table vs 6-month average and top payees beside/below.
- Weekly recap: week summary hero (spent, vs previous week, top categories), then details; week switcher; keep `?week=` links working.
- Bills (/recurring): grouped by due (overdue, next 7 days, later this month, later) with amount, account, next date; add/edit unchanged.

## Next

1. When all agents finish: check every page in the owner's browser (local dev server the owner runs, Chrome extension), send fixes, then `pnpm lint`, `pnpm typecheck`, `pnpm test`, `pnpm --filter @trace/web build`, `pnpm check:env`, commit on develop.
   - API D1 tests can time out when everything runs at once; rerun the failed files alone before calling them broken.
2. Follow-ups already known:
   - Move the hide-balance eye button into the shared page header so every page has it (it lives in `features/overview` now; other features can't import it).
   - A shared summary-tile component (copies in overview and accounts).
   - `components/layout/detail-panel.tsx` and `components/ui/skeleton-card.tsx` still use `rounded-xl`; Home cards use `rounded-lg`.
   - `components/layout/master-detail.tsx` still has the empty "pick one" aside; check whether anything still uses it.
3. Update `docs/progress.md` (state, open items) before shipping. Ship only when the owner says "ship"; the release will be v0.30.0 (feat commits). Android release pause is on: check `git diff --stat origin/main..develop -- apps/mobile` is empty before shipping.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
