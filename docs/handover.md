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

## Step 2 (every other page): committed on develop 2026-12-14

Done and committed: Transactions, Review, Accounts, Credit cards, Categories, Settings, Notifications, Plan, Trends, Weekly recap, Bills, admin pages, plus a sidebar polish (collapse toggle in the header when expanded, hairline above the footer, the account pill shows the email). A guideline audit (design, states, structure, coding) was fixed in the same commit; every page was checked in the in-app browser at 1440, 1280×800 and 390 px, dark and light. Checks: typecheck, lint (6 old max-lines warnings), web 540 and shared 495 tests, web build, `check:env`.

## Next

1. The owner looks at the pages in their own browser and sends any fixes.
2. Leftovers are in `progress.md` Open items ("Web redesign leftovers").
3. Shipped on request 2026-12-14: PR #71 (develop to main, "Release v0.30.0: Web redesign for every page") is open; the owner merges it (merge commit). After merge: check the deploy and Sentry, then empty this file's in-flight part. Android release pause is on: `git diff --stat origin/main..develop -- apps/mobile` must be empty before shipping (it was empty on 2026-12-14).

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
