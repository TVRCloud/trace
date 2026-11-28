# 0006. Categories table

- Status: Accepted
- Date: 2026-11-28

## Context

The old app stored a category as free text on each transaction and budget. That led to an alias table to fold spellings together (`food`, `lunch` and `dining` all became "groceries"). A rename meant rewriting rows, and budgets matched on exact strings.

## Decision

Categories are rows in a `categories` table (per user, kind expense or income, one optional level of subcategory). Transactions and budgets point to them by id. A default set is created at sign-up, and the user can rename, recolour, archive or add categories.

## Consequences

- Renames are one row update; colours and icons live with the category.
- Analytics group by id, with no alias guessing.
- Captured SMS (Phase 2) and the data migration must map text to a category id: rules first, then a fallback category.
