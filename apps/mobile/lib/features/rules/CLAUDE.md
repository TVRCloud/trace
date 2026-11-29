# Rules
Purpose: categorise rules, so the same merchant lands in the same category with the same clean name every time: a tester, the rules in the order they run, add, edit, switch off, reorder, delete with Undo. Opened from Settings > Sources > Categorise rules; the Review sheet can also create one.

## Files
- rules_screen.dart: `RulesScreen` (`DetailScaffold`; `RuleTester` first, then `RuleCard`s in run order; empty, error and "update the server" states; pull to refresh), `RuleTester` (type a merchant, `POST /rules/test` after a 380 ms pause, shows what would be set and the rule that decided; a reply for an older question is dropped), `RuleCard` (a `Slab`: place number, "Merchant contains \"x\"", what it sets as chips, a switch; the switch drops below the text past 130% text), `RulesEmpty`, `RulesSkeleton`.
- rule_sheet.dart: `showRuleSheet` / `RuleSheet`: Merchant / UPI id / Message, Contains / Is exactly, the text to match, a "try it on a sample" check done on the phone (`CategoryRule.matches`), the category grid plus own category, clean name, tags; edit adds Rule is on, Runs Nth of M with earlier and later arrows, Delete rule with Undo. Ends in a pinned `ProgressButton`; unsaved edits ask before closing.
- rule_style.dart: `fieldLabel`, `opLabel`, `whenText`, `thenParts`, `ruleSpoken`, `ordinal`.

## Talks to
- Providers: `rulesProvider` (autoDispose, `lib/core/rules.dart`: list, create, edit, setActive with rollback, delete, move), `rulesApiProvider`; the client is `RulesApi` in `lib/core/api/rules_api.dart` on top of `ReviewApi.call`.
- Web API: GET and POST `/api/integrations/rules`, PATCH and DELETE `/api/integrations/rules/{id}`, POST `/api/integrations/rules/test` (web `src/lib/rule-service.ts`).
- Review: `lib/features/review/txn_review_sheet.dart` offers "Always do this for <merchant>" after the category or the name is fixed; saving the correction then creates a `merchant contains` rule with an Undo snackbar.
- Route: `/settings/rules`, pushed on the root navigator from Settings.

## Rules and gotchas
- Rules are not a realtime resource: the list is autoDispose and fetched each time the screen opens.
- Rules run lowest `priority` first, then oldest; the first match wins. Moving a rule renumbers all priorities 0, 10, 20 ... and writes only the rules whose number changed.
- A rule only fills what the person left at the default (category still "other", a bank-message merchant name, tags added). It never overrides a category or description the person set, and never touches transfers, splits or recurring. There is no "apply to old transactions".
- A rule must set a category, a clean name, an account or tags. The sheet keeps a saved rule's account (the server uses it only for a bank message that matched none of your accounts) but has no control for it.
- PATCH sends only what changed; `null` clears a category or clean name.
- The "Always do this" rule is created after the correction is saved and can never undo it: if the rule fails (for example a duplicate, 409) the snackbar says the correction was saved.
- Every write sends an idempotency key; the sheet keeps one key per distinct save so a retry applies once.
- A 404 that is not `NOT_FOUND` means the server has no rules routes: show "update the server", never crash (`isOldServer`).
- The sheet watches `rulesProvider` in both modes so the autoDispose list stays alive while a save writes through it.

## Tests
- `test/rules_test.dart` (model and matching, API requests and keys, notifier ordering and moves, list, empty, loading, old server, switch with rollback, tester debounce, sheet validation, create, edit, delete with Undo, reorder, discard guard, Review "Always do this", 1x and 2x text in both themes).
- `docs/qa-matrix.md` row 113.

## Last changed
Ticket 154 (no Alerts bell: it is a Settings page); Ticket 49 (Auto-categorise rules and merchant cleanup).
