# Web typography hierarchy audit (2026-12-15)

Read-only audit of `apps/web` and `packages/ui-tokens` against typography hierarchy practice. Verdict: **partly followed, about 6.5/10**. The foundations are strong, but the middle of the hierarchy (section, card title, row) is flat and sometimes inverted.

## Scores
| Rule | Score |
|---|---|
| One modular scale | 5/10 |
| Hierarchy from size and colour over weight | 5/10 |
| One h1 per page, no skipped levels | 8/10 |
| Contrast | 9/10 |
| rem units, resizes to 200% | 10/10 |
| Line length and line height | 9/10 |
| Sentence case | 10/10 |
| Tracking | 9/10 |
| Tabular figures | 10/10 |
| Money as the focal element | 6/10 |

Sources:
- Type scales: https://toptal.com/designers/typography/typographic-hierarchy and https://m3.material.io/styles/typography/type-scale-tokens
- Headings: https://www.w3.org/WAI/tutorials/page-structure/headings/
- Contrast: https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum
- Text spacing: https://www.w3.org/WAI/WCAG22/Understanding/text-spacing
- Line length: https://practicaltypography.com/line-length.html
- All caps: https://practicaltypography.com/all-caps.html
- Typography (Apple HIG): https://developer.apple.com/design/human-interface-guidelines/typography
- `font-variant-numeric`: https://developer.mozilla.org/docs/Web/CSS/font-variant-numeric

## Problems, most visible first
1. **Section titles barely bigger than body text.** The `CardHeader` h2 is 1.0625rem/600 (`card-header.tsx:26`), against a 0.9375rem body and a 2.125rem h1. There is no middle level. Plan's h3 matches the h2s.
2. **Row titles as loud as their amounts.** Both use `text-subhead` 600 (`list-row.tsx:79,87`).
3. **Bricolage under 24px, against design.md.** `index.css` applies `font-display` to h1, h2 and h3. That reaches the 13px group headers, 17px card titles, `FigureList` and the compact `StatTile`.
4. **Key figures smaller than or close to the h1:**
   - Account detail (`account-detail-page.tsx:117`).
   - The `StatTile` on Trends, Bills and Cards.
   - The net worth hero.
5. **Headings weaker than their content:**
   - `ListGroupHeader` (13px muted, over 15px/600 rows).
   - `budget-groups.tsx:49`.
   - `month-end-card.tsx:19` (weight 400).
   - `settings-page.tsx:46` (different from the other sections).
6. **Off-scale shadcn sizes:**
   - Dialog and sheet titles use `text-base font-medium`.
   - `text-sm` appears in dialog, sheet, field, label, tabs and the sidebar.
7. **Redundant tokens:**
   - `label` = `headline`.
   - `body` and `headline` are the same size.
   - `subhead` and `body-sm` are the same size.
   - `caption` = `footnote`.
   - `callout` sits between steps.
8. **10px text:** `trend-bars.tsx:102`.
9. **Light amber fails contrast:** 3.3–4.0 (`receipt-hero.tsx:29`).
10. **Tracked small text:** `card-face.tsx:72` and `dropdown-menu.tsx:200`.
11. **Grey text:** ink2 and ink3 are almost the same shade in light theme. In dark theme, ink3 on the plan wash is 4.34, just under 4.5.

## Target scale (keep token names, change values; weights 400, 500 and 600 only)
| Role | Class | rem | Weight |
|---|---|---|---|
| Hero figure | `text-figure-lg` | clamp 3–4.5 | 600 |
| Page figure | `text-figure` | clamp 2.25–2.75 | 600 |
| Page title h1 | `text-title1` | 1.75 | 600, Bricolage |
| Dialog title | `text-title2` | 1.375 | 600 |
| Section/card h2 | `text-title3` | 1.25 | 600, Inter |
| Stat figure | `text-title1` (compact `title2`) | 1.75 | 600, tabular |
| Sub-section h3 / small figure | `text-headline` | 1.0625 | 600 |
| Row title | `text-subhead` | 0.9375 | 500 |
| Row amount | `text-subhead font-semibold` | 0.9375 | 600 |
| Body | `text-body-sm` | 0.9375 | 400 |
| Inputs, intros | `text-body` | 1.0625 | 400 |
| Meta, labels, group headers | `text-footnote` | 0.8125 | 400 (headers 600) |
| Caption (floor) | `text-caption2` | 0.75 | 500 |

## Plan
- **Agent A:** tokens, `index.css`, `components/ui/**` and design.md.
- **Agent B:** `components/layout/**` and `features/**`.
- **Afterwards:** run lint, typecheck and the tests. The routes-render test guards the one-h1 rule.
