# 0003. Money as integer minor units

- Status: Proposed
- Date: 2026-11-28

## Context

Floating-point numbers can't represent most decimal amounts exactly (0.1 + 0.2 is not 0.3). The old app already stored integer cents and this worked well.

## Decision

Every amount is an `INTEGER` count of the currency's minor unit (paise for INR), in the database, the API and the code. Conversion to a display string happens only in the UI, through helpers in `packages/shared`. Each user has one base currency (ISO 4217) in `user_settings`.

## Consequences

- Sums and comparisons are exact.
- Currencies with zero or three decimal places need the exponent when displaying. Phase 1 supports two-decimal currencies only, like the old app.
- Foreign-currency spend (Phase 5) stores the original amount and currency beside the base amount.
