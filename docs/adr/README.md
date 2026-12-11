# Architecture decision records

One file per decision that is hard to reverse. Format: [Michael Nygard's ADR template](https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions) (context, decision, consequences).

To add one, copy `template.md` to `NNNN-short-title.md` with the next number. Don't edit an accepted ADR's decision; write a new ADR that supersedes it.

| # | Title | Status |
|---|---|---|
| 0001 | [Stack and monorepo](0001-stack-and-monorepo.md) | Accepted, amended by 0010 and 0013 |
| 0002 | [UUIDv7 ids](0002-uuidv7-ids.md) | Accepted |
| 0003 | [Money as integer minor units](0003-money-integer-minor-units.md) | Accepted |
| 0004 | [Sync columns and soft delete](0004-sync-columns-and-soft-delete.md) | Accepted |
| 0005 | [Derived balances and local date](0005-derived-balances-and-local-date.md) | Accepted |
| 0006 | [Categories table](0006-categories-table.md) | Accepted |
| 0007 | [Web app as a cache-first SPA](0007-web-spa-cache-first.md) | Accepted |
| 0008 | [Encrypted env files with dotenvx](0008-dotenvx-encrypted-env.md) | Accepted |
| 0009 | [Password hashing sized for the Workers Free plan](0009-password-hashing-free-tier.md) | Accepted |
| 0010 | [One Worker for web and API, one environment](0010-single-worker-single-environment.md) | Partly superseded by 0011 |
| 0011 | [Separate app and api Workers joined by a service binding](0011-separate-app-and-api-workers.md) | Accepted |
| 0012 | [Batched capture and sync for the mobile app](0012-batched-capture-sync.md) | Proposed |
| 0013 | [pnpm, Turborepo and feature folders](0013-pnpm-turborepo-feature-folders.md) | Accepted |
| 0014 | [Session checks verify the signed cookie cache without Better Auth](0014-fast-session-check.md) | Accepted |
| 0015 | [Session security rules on top of Better Auth](0015-session-security-rules.md) | Accepted |
| 0016 | [One response format for every API endpoint](0016-api-response-format.md) | Accepted |
| 0017 | [Shared design tokens and the UI stack](0017-design-tokens-and-ui-stack.md) | Accepted |
| 0018 | [Layered folder structure inside the apps, enforced by lint](0018-app-folder-structure.md) | Accepted |
| 0019 | [Logging and error tracking behind one switchable interface](0019-logging-and-error-tracking.md) | Accepted |
| 0020 | [App controls and an admin role in the database](0020-app-controls-and-admin-role.md) | Accepted |
| 0021 | [A secured admin area on the web](0021-admin-area-security.md) | Accepted |
| 0022 | [Android release builds in GitHub Actions](0022-android-release-builds.md) | Accepted |
| 0023 | [In-app updates for the sideloaded Android app](0023-in-app-updates.md) | Accepted |
| 0024 | [Accounts: parity with the old app, plus safer rules](0024-accounts.md) | Accepted |
| 0025 | [SMS and notification capture, and the Review inbox](0025-sms-capture-and-review.md) | Accepted |
| 0026 | [The Android app is Flutter, not Expo](0026-flutter-android-app.md) | Accepted |
| 0027 | [Messages kept on the phone: Review preview and unmatched log](0027-messages-kept-on-the-phone.md) | Accepted |
| 0028 | [Credit lines: cards that share one limit](0028-credit-lines.md) | Accepted |
| 0029 | [Recurring bills, weekly review and spend limits](0029-recurring-weekly-review-limits.md) | Accepted |
| 0030 | [Log the format of messages no parser could use](0030-capture-formats.md) | Accepted |
| 0031 | [Deleting your account: immediate and permanent](0031-delete-account.md) | Accepted |
| 0032 | [Saves that survive a weak connection](0032-saves-that-survive-a-weak-connection.md) | Accepted |
| 0033 | [Account balances from a rollup kept by triggers](0033-account-balance-rollup.md) | Accepted |
| 0034 | [Account email: password reset and verification over Gmail SMTP](0034-account-email.md) | Accepted |
| 0035 | [Budgets repeat until they are ended](0035-budgets-repeat-until-ended.md) | Accepted |
| 0036 | [Spending split and left to spend: one plan engine for every screen](0036-spending-split.md) | Accepted |
