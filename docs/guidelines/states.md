# UI states

Every screen in Trace is designed for more than its happy path. This guideline covers the ten states every data view or flow must handle, on web and Android. Visuals come from [design.md](design.md) (tokens, type, motion); error reporting from [coding.md](coding.md#logging-and-error-tracking-adr-0019).

**Rule zero:** a blank region is never an acceptable state. A screen isn't done until its empty, loading, error and offline states are designed.

Sources: NN/g, GOV.UK Design System, IBM Carbon, Android permission guidance, SAP Fiori timing, Baymard (list at the end). Timing numbers marked *(ours)* are our choices, not research results.

## 1. Empty

- **Say why it's empty, then give the one way to fill it:** one primary action, plus an optional text link.
- **A variant per cause:**

| Cause | Example | Action |
|---|---|---|
| First use | "No transactions yet. Add one, or turn on SMS capture to log UPI and card spends for you." | **Add transaction** |
| Nothing in this period | "Nothing spent in March." | **Go to February** |
| All done | "All caught up. Nothing waiting for review." | none |
| Filtered to nothing | "No transactions match 'Food · over ₹5,000'." | **Clear filters** |

- **Never show "empty" while loading.** Fetch first, then decide which state to show (NN/g).
- **Illustration:** optional, small, single tone from the tokens, `aria-hidden`. Skip it for the filtered and all-done variants.
- **Keep the page's chrome** (header, filters, New entry) so people can still act.
- **Components:** `EmptyState` (web `components/feedback`, mobile `components/ui`). Inside a panel that keeps its header (Plan budgets, Bills), web uses `layout="inline"`: one row, never a tall empty box.

## 2. Loading

| Expected wait | Show |
|---|---|
| Under 300 ms | Nothing (the pressed state only) |
| 300 ms to about 10 s, a content area | **Skeleton** shaped like the content |
| 300 ms to about 10 s, one action (save, sign in) | Spinner inside the button or row |
| Over 10 s, or measurable (import, statement parse) | Determinate progress bar with text: "Importing 120 of 450" |

- **Reserve the space from the first paint:** every region renders its skeleton from the start; before 300 ms it is invisible and `aria-hidden` (`Reserved`, `components/feedback`), never null or an empty div, so content arriving never pushes the page down (Home moved 0.18 CLS before this). `QueryState` does it for every page; skeleton heights must match the content. Build the skeleton from the real wrappers with `SkeletonText` (transparent real text on a bone) and the real shared boxes, rather than guessing pixel heights; a row skeleton is `SkeletonRows` (the `ListRow` box).
- **No flicker:** wait about 300 ms before showing any indicator. Once shown, keep it at least 500 ms (design-system practice; sources range from 200 to 500 ms). One shared `useDelayedLoading` hook per app.
- **Skeletons mirror the real layout:** same row heights, a circle for the category tile, two text bars, and an amount block on the right. Never a frame-only skeleton (header with an empty body), which reads as broken (NN/g).
- **Motion:** a slow opacity pulse (about 1.5 s per cycle), not a shimmer. With reduce motion on, the skeleton holds still.
- **Where skeletons go:** containers and data only (lists, cards, charts). Never on buttons, inputs, menus, toasts or dialogs (Carbon).
- **Refetching with data on screen:** keep the data and show a thin top progress line (web) or the pull-to-refresh spinner (mobile). Never swap cached data back to a skeleton.
- **Optimistic updates:** for low-risk, reversible edits (category, note, mark reviewed, delete with undo). Update at once and roll back on failure with a toast: "Couldn't save the category. Try again." Never for imports or anything that reads as moving money.
- **Accessibility:**
  - Web: `aria-busy="true"` on the loading region, and "Loading transactions" announced once, politely.
  - Mobile: the skeleton is one element labelled "Loading", with its bars hidden from the screen reader.
- **Mobile: layout never shifts while loading** (`apps/mobile/lib/shared/CLAUDE.md` has the API; `test/helpers/no_shift.dart` the test):
  - Every section's slot exists from the first frame. `AsyncView` lays its skeleton out invisibly for the first 300 ms, never `SizedBox.shrink`.
  - A loading skeleton has the same structure and heights as the loaded widget at every text scale: build it from the real text styles (`SkeletonText`) and the shared row skeletons (`SkeletonListRow` for `ListRow`, `SkeletonLedgerRow` for `LedgerRow`, `SkeletonSectionHeader`, `SkeletonDayHeader`), never fixed pixel bars or boxes.
  - A section fed by a second provider renders a same-height placeholder until its data lands (`ReservedSlot`), never `SizedBox.shrink` or `if (data != null)`.
  - A key change (month, week, filter) keeps the previous data dimmed until the new data arrives (`AsyncView(keepPrevious: true)`); a skeleton is only for a first load.
  - Banners never push content on start: the offline banner waits for the start-up grace; a real change of connection afterwards may push, animated.
  - Each screen has a no-shift test: `expectNoShift` records the y of the widgets below each region at 0 ms, 350 ms and once loaded, and fails on any move over 0.5 px.

## 3. Errors

- **Smallest scope that failed:**
  - a field: inline;
  - a card or widget: in place, with Retry;
  - the page's data: an in-page error, with the shell kept;
  - a crash: the error boundary (`RouteError` web, `ScreenError` mobile).
- **Every message says** what happened and what to do, and offers Retry when retrying can help. On mobile the button reads **Retry** on every screen.
- **Never blame the person.** Don't use "invalid", "illegal", "oops" or a raw code as the headline (NN/g, GOV.UK).
- **Keep what they typed.** A failure never clears a form (except the password on a failed sign-in).
- **Reference:** show it in small secondary text with a copy button ("Reference 8f3a2c1d"). It's the request id or the report reference, so support can find the log line (ADR 0019). Never show stack traces.
- **Copy:**

| Case | Message | Action |
|---|---|---|
| Couldn't load | "Couldn't load your accounts. Check your connection and try again." | **Retry** |
| 404 | "This page doesn't exist. It may have moved or been deleted." | **Go home** |
| 500 | "Something went wrong on our side. Your data is safe. Try again in a minute." | **Retry**, plus the reference |
| Crash | "This page didn't load. Something went wrong on our side, not yours. Your data is safe." | **Retry**, **Go home**, plus the reference |

- **Boundaries:** one per route on web and per screen on mobile, so one broken part never blanks the app. Each reports the error (ADR 0019).
- **Accessibility:**
  - In-place errors use `role="alert"`.
  - A full-page error moves focus to its heading.
  - Red is never the only signal: always an icon plus text.

## 4. Offline

- **Never blank the screen.** Keep showing what's loaded or cached, with "Updated 10:42 am" (a relative time within the day).
- **A banner, not a page:** a persistent, non-blocking banner at the top: "You're offline. Showing saved data." It stays as long as the condition lasts, so it isn't a toast.
- **Writes while offline:**
  - Mobile: reads come from local SQLite (ADR 0012); safe writes (add or edit a transaction) are queued and marked "Waiting to sync".
  - Web (issue #56): a save that can't reach the API keeps the form open with **Save when connection is back** and **Try again**. A queued save goes to a pending list in browser storage (same id, so a repeat is safe), shows as "Sending…" in its list, and is sent on reconnect or return to the tab; writes that point at a queued new account wait for it. If the API then says no, the item reads "Couldn't save, tap to fix" and reopens the form with what was typed. Sign-out clears the list.
  - Destructive or bulk actions are never queued: on web they're disabled with the reason: "Connect to the internet to delete this."
- **Reconnecting:**
  - Retry with backoff: 1 s, 2 s, 4 s, up to 30 s.
  - The banner turns to "Back online" for 3 s, then sync runs quietly.
  - A sync conflict shows one toast with **Review**.
- **Detection:** a failed request is the truth; the OS flag alone isn't. Web uses `navigator.onLine` plus failed fetches; mobile uses NetInfo.
- **Accessibility:** the banner is `role="status"` (polite) and never takes focus.

## 5. Slow network

| Time | Show |
|---|---|
| 0 to 300 ms | Nothing |
| 300 ms to 5 s | Skeleton or spinner |
| After 5 s *(ours)* | Add "Still loading. Your connection seems slow." |
| After 15 s *(ours)* | Stop: the error state with **Retry** (mobile auth already times out at 10 s). Web requests time out at 15 s |

- **Saves on a weak line (issue #56):** a lost connection or timeout is retried about 3 times with backoff and jitter, sending the same id. After 3 s the form says "Weak connection, still saving…" (no error while it tries). A timeout is "not confirmed", never "failed": the same-id retry settles it. Open forms keep a draft that survives a reload ("Restored what you were typing", **Start over**). A 409 on an edit reads "Changed on another device" with **Use the latest** and **Keep mine**.
- **Long jobs (import, export):** offer **Cancel**, let people keep navigating, and finish in the background with a toast (or a notification on mobile).
- **Stay usable:** navigation, back and already-loaded sections keep working. Never a full-screen blocking spinner for a read.
- **Partial first:** show what arrives (balances before the chart) instead of waiting for everything.

## 6. No search results

- **Repeat the query:** "No results for 'swigy'."
- **Correct typos:** "Showing results for **swiggy**. Search instead for 'swigy'."
- **Offer ways out:**
  - **Clear filters** when filters are on.
  - A hint: "Try a merchant, an amount like 499, or a UPI id."
- **Matching:**
  - Ignore case and accents.
  - Prefix match, plus edit distance 1 for terms of 4 to 7 characters and 2 for 8 or more.
  - Search merchant, note, category, UPI handle and amount (₹499, 499 and 499.00 all match).
  - Search the local cache first for instant results, then the server.
- **Accessibility:** announce the count ("3 results", "No results") politely, after a 500 ms pause in typing, never on every keystroke.

## 7. Permission denied

**Phone permissions (SMS, notifications):**
- **Ask in context**, when the person turns the feature on; never at launch.
- **Explain first** with our own screen: what is read, why, and what stays on the phone. "Trace reads bank and UPI messages to log spends for you. Only messages from banks are read, and they stay on your phone." Buttons: **Continue** and **Not now**. Don't label it "Allow", so it isn't mistaken for the system dialog.
- **If denied, keep working:**
  - Manual entry still works.
  - The SMS card says "SMS capture is off. Add spends yourself, or turn it on in Settings." with **Open settings**.
- **After two denials,** Android stops showing its prompt: detect this and go straight to the Settings path. Don't nag; raise it again only where the feature is used.
- **Notifications** (Android 13+): ask after the first budget or reminder is created, not on first run.

**Server 403:**
- "You don't have access to this." with **Go home** and the reference. Never a bare "Forbidden" and never a dead end.
- **Session not fresh** (`SESSION_NOT_FRESH`, ADR 0015): "For your security, sign in again to continue." Re-auth in place, then retry (section 8).

## 8. Session expired

- **Never lose input.** Form state stays in memory; mobile also saves drafts while typing.
- **Sign in again in place:** a dialog (web) or bottom sheet (mobile), for the same account only (another account would receive these unsaved changes).
  - Copy: "You've been signed out. Sign in to continue. Your changes are kept."
  - After sign-in, retry the failed request and close the dialog; the person stays on the same screen.
- **When in-place sign-in isn't possible** (session revoked from another device): go to sign-in with a return path and restore the draft afterwards.
- **Keep it rare:** sessions slide for 7 days of use (ADR 0015).
- **Accessibility:** focus moves into the dialog and returns to the control that triggered it.

## 9. Form validation

- **When to validate:**
  - On blur, never while someone is typing a field for the first time.
  - Once a field shows an error, re-check it live so the error clears the moment it's fixed.
  - Password rules are a live checklist.
  - Everything is checked on submit, and the server checks again.
- **Where messages go:**
  - Directly under the field, with an icon so colour isn't the only signal.
  - Web: linked with `aria-describedby`, plus `aria-invalid="true"` on the input.
  - One error on submit: focus that field.
  - Two or more errors: a summary at the top ("There's a problem", web) linking to each field, and focus moves to it. Mobile scrolls to and focuses the first.
- **Wording:** specific, in the label's words. An instruction for an empty field, a description for a wrong value:
  - "Enter an amount"
  - "Amount must be more than ₹0"
  - "Enter a UPI id like name@bank"
  - "Date can't be in the future"
  - Never "Invalid input" or "This field is required".
- **Submit button:** enabled until pressed, because a disabled button hides why someone can't continue (GOV.UK). While submitting, it shows a spinner and ignores repeat taps; the server is idempotent.
- **Money input:**
  - Numeric keypad, ₹ prefix, Indian grouping on blur (1,25,000), at most 2 decimals.
  - Stored in paise (ADR 0003).

## 10. Success

- **Match the weight to the action:**

| Action | Confirmation |
|---|---|
| Routine edit | None, or the change shows in place |
| Add or delete | Toast |
| Finished a multi-step flow (import, account linked) | Success screen with next steps |

- **Toasts:**
  - Copy: short past tense, the outcome, at most one action. "Transaction added · ₹249 to Food"; "Deleted 3 transactions" with **Undo**.
  - Timing: 4 to 6 s without an action, 8 to 10 s with one. Pause on hover or focus (web).
  - An action in a toast must also be reachable elsewhere (WCAG 2.2.1); Undo is also in the item's menu.
- **Undo over confirm:** for reversible actions, soft delete (we already have `deleted_at`) and offer **Undo** for about 8 s. Keep confirm dialogs for irreversible or bulk actions, and name the consequence on the button: "Delete 214 transactions".
- **Success screens:** say what happened and what's next. "Imported 450 transactions from your HDFC statement. 12 need a category." with **Review 12** (primary) and **Done**.
- **Haptics (mobile):**
  - Light tap on toggles and selection.
  - Success haptic when a flow completes; warning haptic on a failed submit.
  - None on scrolling or routine taps.
- **Accessibility:**
  - Toasts are `role="status"` (errors `role="alert"`) and never take focus.
  - Success screens focus their heading.

## Web and mobile

| | Web | Mobile |
|---|---|---|
| Short message | Toast (sonner), bottom right; bottom centre on narrow screens | Toast above the tab bar |
| Sign in again, confirm | Dialog | Bottom sheet |
| Refresh | Thin top progress line | Pull to refresh |
| Offline writes | Saves: "Save when connection is back", then "Sending…". Deletes and bulk: disabled, with the reason | Queued, "Waiting to sync" |
| Haptics | None | `HapticFeedback` through `lib/shared/haptics.dart` |
| Reduce motion | `prefers-reduced-motion` | the system "remove animations" setting |

## Checklist

- [ ] Empty, loading, error, offline and no-results states designed for the screen.
- [ ] Indicators wait 300 ms and stay at least 500 ms; skeletons hold still under reduce motion.
- [ ] Mobile: no layout shift while loading (slots from the first frame, skeletons measured against the real widgets at 1x and 2x text, second-provider sections reserved, key changes keep the old data), with an `expectNoShift` test.
- [ ] Errors keep input, offer Retry where it helps, show the reference, and are reported only when unexpected.
- [ ] Permissions are asked in context, explained first, and the feature degrades instead of dead-ending.
- [ ] Focus and live-region behaviour set for every state change.
- [ ] Copy uses ₹ and Indian grouping, and never blames the person.

## Sources

- NN/g:
  - [Skeleton screens](https://www.nngroup.com/articles/skeleton-screens/)
  - [Progress indicators](https://www.nngroup.com/articles/progress-indicators/)
  - [Empty states](https://www.nngroup.com/articles/empty-state-interface-design/)
  - [Error messages](https://www.nngroup.com/articles/error-message-guidelines/)
  - [Form errors](https://www.nngroup.com/articles/errors-forms-design-guidelines/)
  - [No-results pages](https://nngroup.com/articles/search-no-results-serp/)
- [Baymard: no results](https://baymard.com/blog/no-results-page)
- GOV.UK Design System:
  - [Error summary](https://design-system.service.gov.uk/components/error-summary/)
  - [Error message](https://design-system.service.gov.uk/components/error-message/)
  - [Button](https://design-system.service.gov.uk/components/button/)
  - [Problem pages](https://design-system.service.gov.uk/patterns/problem-with-the-service-pages/)
- [Carbon: loading](https://carbondesignsystem.com/patterns/loading-pattern/)
- [Android: requesting permissions](https://developer.android.com/training/permissions/requesting)
- Timing practice:
  - [SAP Fiori: timing](https://www.sap.com/design-system/fiori-design-web/v1-145/foundations/interaction/timing)
  - [spin-delay](https://github.com/smeijer/spin-delay)
