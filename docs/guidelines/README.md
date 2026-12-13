# Guidelines

The rules every change in Trace follows. Read the one that matches your change before writing code.

| Guideline | Covers |
|---|---|
| [design.md](design.md) | Visual language, colour, type, layout and responsiveness, components, states, forms, motion, accessibility, copy |
| [states.md](states.md) | Empty, loading, error, offline, slow network, no results, permission denied, session expired, form validation, success: rules, timings, copy |
| [structure.md](structure.md) | Repo layout, the layers inside each app (shared → features → routes), import rules, where new code goes, naming |
| [coding.md](coding.md) | TypeScript, naming, functions vs hooks vs components, data and state, API code, errors, config and secrets, imports, comments, tests |

Related:
- [performance.md](../performance.md): speed budgets.
- [conventions.md](../conventions.md): git, API response format, database changes.
- [adr/](../adr/): why each decision was made.

## Enforced by tools

`pnpm check` runs these:
- **ESLint:** layer imports (features don't import each other; shared code doesn't import features or routes), no `../../`, kebab-case names, `max-lines` (warning at 250, every line counted), and API module boundaries (`API_MODULE_IMPORTS`).
- **TypeScript:** strict typecheck.
- **Vitest:**
  - token contrast (4.5:1 in both themes) and that `tokens.css` matches the tokens;
  - unit tests;
  - the class merger knows the type scale.
- **Env check:** no plaintext secrets in committed env files.

## Checklist before merging

- [ ] Code is in the right layer and folder ([structure.md](structure.md#where-new-code-goes)); routes are thin.
- [ ] Pure functions are in `utils/` with tests; hooks are in `hooks/`; API calls are in `api/`.
- [ ] UI uses tokens only; web has no pixel widths or font sizes; light, dark and narrow-to-wide checked ([design.md](design.md#before-you-merge-ui)).
- [ ] Loading, empty and error states are handled; errors use `{ code, message }`.
- [ ] New endpoint: Bruno request plus error cases, OpenAPI error responses.
- [ ] Docs updated in the same commit (features, database, guidelines, ADR when a decision is made).
- [ ] `pnpm check` is green.
