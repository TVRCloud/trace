# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-14

## Current task

v0.30.1 (PR #72) is merged; its deploy/Sentry check and release record are still to do.

Done (2026-12-14, on develop, not shipped): admin console redesign (figure band, filters in table headers, set column widths, shorter charts, App controls 48rem column) and wide lists (`app-page` 80rem cap, `ListRow` ledger `cells` from 48rem list width). Checked in Chrome at 1512px. Known gap: Bills group totals don't line up with amounts on rows that show Add and Skip. Phone width not re-checked in the browser (the window would not resize); below 48rem of list width the row is unchanged.

Committed 2026-12-14: shared owed per credit line (9e40191), fill width + Bills alignment (dfc4645). Android owed per card is an open item in progress.md (release pause).

Committed: tidier sidebar (12864fb), Transactions month panel + denser ledger (438000e).

Committed: Credit cards shows cards without card details (b7fccba); responsive round (PageHeader compact actions + container-query layouts, toolbar scroll row, segmented wrap, admin tables fixed, figure band balance, 2.75rem touch targets). Checked at 375/820 via same-origin iframes in the signed-in Chrome tab.
Next: owner review; v0.30.1 deploy/Sentry check and release record still open; ship only on "ship".

Phone work (Android pause lifted 2026-12-14). Dock: owner picked option 2 of the canvas https://claude.ai/artifact/TAN3mLPAJhN2QkPgQYNMod ("Glass bar that shrinks": frosted capsule, icons only with a lens on the open tab; while scrolling down it shrinks to a pill naming the tab plus a small +), with the + in the existing primary colours. A Sonnet agent is building it in apps/mobile/lib/shared (split into lib/shared/dock/*), with golden and widget tests. Next: review goldens, flutter analyze/test, commit; offer the same dock on the web phone tab bar.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
