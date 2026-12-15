# Handover: work in flight

Read this first if you are picking up from another session, after [progress.md](progress.md) (project state, owner's rules, gotchas). This file covers only the work happening right now: what is done, what is running, what comes next. Update it after every step (commit, agent finished, owner decision), and empty the "In flight" part once the work ships.

Last updated: 2026-12-15

## Current task

1. Android loading layout shifts (audit `docs/research/mobile-loading-shift-audit.md`). Step 0 committed (411e981, 23d2976). Screens done by 3 agents (uncommitted): Home and Activity, money screens, lists and settings; full run green before review (2136 tests, 104 goldens; intended Home PNGs redrawn). Review found 2 bugs and 5 risks; a Sonnet agent is fixing them. Then re-run every check, commit, push.
   - Owner decision 2026-12-15: Home's "Needs you" stays below Latest transactions in one column (it fills in late; there it pushes nothing). Fix the Home feature-map row, which still lists it twice.
2. Web typography fix (owner said go 2026-12-15; audit `docs/research/typography-audit-web.md`): agent A works on tokens, `index.css`, `components/ui` and design.md; agent B on `components/layout`, navigation and features. The page title shrinks from 2.125rem to 1.75rem (approved).
3. Next: Android typography (`docs/research/typography-audit-android.md`) after the loading work is committed.
Done earlier today: web hide-balance eye (ba26aaa), Android month sheet line figures (d70b55d).
Owner phone checks still open: v0.32.0 Transactions header, update sheet notes, dock, shared-card figures.

## Local testing

- The owner runs `pnpm dev`; the web app is at http://localhost:5173. Never start servers yourself.
- Local test account: `amegh2002+local@gmail.com`, admin in the local database. The owner knows the password; never write it in files or chat.
- Local sample data (3 accounts, 9 transactions) was added through the API in the browser.
- A second local-only account for Claude's UI checks (not admin; 3 accounts, 16 transactions, 3 budgets, 4 bills, a 50/30/20 split) has its email and password in `bruno/.env` (gitignored) as `TRACE_LOCAL_EMAIL` / `TRACE_LOCAL_PASSWORD`. Sign in through the in-app browser with them; never write the values anywhere else.
