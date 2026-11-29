# Data
Purpose: take transactions out as a CSV and bring a statement in. Opened from Settings > Your data (`/settings/data`). The server does the reading, matching and duplicate checks; the app picks files, shows what the server says and asks the few things it needs.

## Files
- data_screen.dart: `DataScreen` (`DetailScaffold`; two `Slab` tiles, Export and Import, and a line on where files go). Clears leftover export files from the cache when it opens.
- export_screen.dart: `ExportScreen`: account rows ("All accounts" first), period rows (This month, Last 3 months, This year, Everything, Choose dates with From and To pickers), the row count when done, a warning when the file was cut at 20,000 rows, an empty message, and a `ProgressButton` that downloads the CSV and opens the share sheet.
- import_screen.dart: `ImportScreen`: file row, account rows, then by state: reading, "Match your columns" (the server could not map the file), error, or the preview (`_PreviewView`: new transactions figure, in the file, already there, cannot read, money in and out, warnings, the day-first or month-first question, columns, first rows, rows it cannot read, options, and the Add button) and `_Done` (what was added).
- mapping_sheet.dart: `showMappingSheet` / `MappingSheet`: which header is the date, amount (or money out and money in), description, category, type, note, tags, and how the sign of an amount reads. Each field opens a small picker of the file's headers. Continue stays off until a date and an amount are chosen.
- data_widgets.dart: `DataHero`, `AccountChoice` (active accounts from `accountsProvider`), `DataError` (fixed copy only).

## Talks to
- State: `lib/core/data.dart`: `exportProvider` and `importProvider` (both autoDispose Notifiers), `dataApiProvider`, `dataFilesProvider` (a seam over the file picker, the share sheet and the cache folder; tests supply a fake), helpers `countCsvRows`, `decodeCsvBytes`, `csvFromBytes`, `periodRange`.
- API client: `lib/core/api/data_api.dart` (`DataApi`, models, `importCode`, `needsMapping`, `importUnsupported`, `dataErrorMessage`) on `ReviewApi`; `ReviewApi.getText` for the CSV answer.
- Web API (all `/api/integrations/`): GET `export/transactions` (CSV; `X-Export-Rows`, `X-Export-Truncated`), POST `import/preview`, POST `import/commit` (`Idempotency-Key`). Web code: `src/lib/transaction-export.ts`, `csv-import.ts`, `transaction-import.ts`.
- Packages: `file_picker` (pick a CSV), `share_plus` (share sheet), `path_provider` (cache folder).
- Routes: `/settings/data`, `/settings/data/export`, `/settings/data/import`, pushed on the root navigator from Settings.

## Rules and gotchas
- Nothing from a file is logged or kept: the text lives only in `ImportState` while the import screen is open, the picker's cache copy is cleared after reading, and error copy is fixed words (`dataErrorMessage`), never the server's own text. Hide balance masks every amount in the preview (totals and sample rows).
- The file is checked on the phone with the server's own limits, before any upload: more than 1,000,000 characters (the server counts characters of the text, not bytes; a file is read in full only up to four times that many bytes), a text whose JSON form passes the server's 1.1 MB body cap, empty, unreadable, or more than 500 rows. Rows are counted the way the server's parser reads: a quote opens a quoted cell only at the very start of a cell (`12" pizza` is plain text), doubled quotes are one quote, a line break inside quotes stays in the cell, blank lines are not rows, and the delimiter is the server's choice (`,` `;` tab `|` by the first line). A Latin-1 file is read as Latin-1 when it is not valid UTF-8; a byte-order mark is dropped.
- `dateOrder` has no default. When the preview says `ambiguousDates`, Add stays off until Day first or Month first is chosen (each choice asks the server again). Picking a new file clears the date order, columns and amount reading; choosing another account keeps them.
- Columns: the server's guess becomes the working mapping; the sheet changes it and asks again. A `NEEDS_MAPPING` error (headers and missing fields in `error.details`) opens the same sheet. `ApiException.details` carries the envelope's `error.details`.
- Every row goes into the one account chosen, even when an export from all accounts has an `account` column. The Import screen says so.
- Preview waits up to 70 s and Add up to 80 s (`DataApi.previewTimeout`, `commitTimeout`; the server may take 60 s for 500 rows), passed to `ReviewApi.request(receiveTimeout:)`.
- An Add that ends without an answer (a timeout or dropped connection, a server fault, or a success status with a reply the app cannot read; a 409 is not one) may have written rows. One rule covers it: `ImportState.duplicatesLocked` is set for good, until the person leaves the Import screen, and "Add the ones already there" is forced off and disabled ("Off for now: some rows may already be added") whatever file, account or setting changes afterwards; `setIncludeDuplicates(true)` does nothing, and every Add sends `addDuplicates` (the switch and not locked). Later Adds rely on the server's own duplicate skipping. The lock is the only logic: the note (`lostAccountId`, `lostAccountName`, `lostFile`; `lostHere` is true for that file on that account) is copy. It shows on the preview and above a failed read, is kept across file picks and account changes, and clears when the person dismisses it or an Add for that very file and account goes through. After a lost Add the preview is dropped and read again (Add stays off while it loads), and a retry of the same request keeps its key (the server replays the first result if it finished). Picking the same bytes again is a new request with a new key, which is fine because of the lock.
- Rows the server could not read are listed with its message, which echoes the cell. With hide balance on, an amount, debit or credit cell is not echoed (fixed words instead).
- While an Add is on its way the file row, the account rows and every setting do nothing (the notifier ignores them), so what is being added cannot change under it.
- Both option rows are tappable as a whole and speak their name and state.
- The commit key is made once per distinct request (this very file by identity, since the text is about 1 MB, plus account, columns, date order, amount reading and both switches); a changed field also reads the file again before Add, so each of them gives a new key and a fresh preview (tested per field). A retry of the same request, after a lost answer or a 409 (another import is running), reuses it; a changed request, or a refusal below 500 other than 409, gets a new one.
- An older preview answer that arrives after a newer question is dropped (round counter).
- Add the ones already there is off and Change the account balance is off by default, matching the server; the button counts `willImport` (new rows plus duplicates when switched on).
- Export leaves out voided and deleted entries, transfers, and planned payments that have not happened yet (the server keeps unreviewed captures). The file is written to the cache `exports/` folder, shared, and deleted when the share sheet reports a result; when the platform cannot tell (`unavailable`) it stays until the next export or until Your data opens, because the receiving app may still be reading it. Zero rows says so and shares nothing. Choose dates needs both ends in order.
- A 404 that is not the API's own `NOT_FOUND` is an older server: "Update the server", no retry button. Never crash on it.
- After a commit the screen refreshes accounts, Home and Activity (realtime would too, but the screen does not wait for it).

## Tests
- `test/data_test.dart` (CSV helpers, `periodRange`, `DataApi` requests, headers and parsing, error copy, export and import flows including ambiguous dates, columns, stale answers, keys and retries, screens at 1x and 2x text in light and dark, masking, old server, file too big).
- Screenshots: `tool/shots/shots_test.dart` renders data, export, import (start, preview, preview at 2x, columns sheet, done).
- `docs/qa-matrix.md` rows 121 to 123.

## Last changed
Ticket 154 (no Alerts bell: Settings pages); PR #131 (ticket 59: export and import; review fixes for the file limits, timeouts, lost answers, row messages and copy).
