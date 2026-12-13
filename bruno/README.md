# Bruno collection

Every Trace API endpoint, ready to send from [Bruno](https://www.usebruno.com/). Folders match the API's feature modules (`apps/api/src/modules/<feature>`), and every request has tests, so running a folder doubles as a smoke test.

Format: OpenCollection YAML (Bruno 3.1+ default). Plain files in git, no Bruno account.

## Setup

1. Install Bruno (desktop app, 3.1 or later).
2. `cp bruno/.env.sample bruno/.env`, then fill in a **throwaway** test account. `bruno/.env` is gitignored.
3. In Bruno: **Open Collection** and pick the `bruno/` folder.
4. Choose an environment (top right):
   - **Local**: `pnpm dev:api` running (http://localhost:8787, local D1).
   - **Production**: the live app. Creates real rows in the production database, so delete test accounts after use.
5. Keep **Preferences → General → Store Cookies automatically** on. Auth works through cookies, as in the browser.

## Production guard

Requests that change data (anything but GET) are blocked on **Production** unless `bruno/.env` has `TRACE_ALLOW_PROD_WRITES=true`. Reads still run. Turn it on only while deliberately testing, then delete the test account.

## Run

- One request: open it and press send. Each request's **Docs** tab explains what it does.
- A whole folder in order: right-click → **Run**. `auth` goes sign-up → sign-in → session → change password (and back) → sign-out, leaving the account as it started.
- `Sign up` returns 422 once the account exists; that's expected on later runs.

## Layout

```
bruno/
├── opencollection.yml      Collection settings; sends Origin on every request
├── environments/           Local.yml, Production.yml (no secrets; they read bruno/.env)
├── .env.sample             Variable names for bruno/.env
├── system/                 health, OpenAPI document, unknown route
├── auth/                   Better Auth endpoints, in run order (seq)
│   ├── errors/             error cases: wrong password, invalid input, foreign origin, signed out
│   └── delete-account/     sign up a throwaway account, delete it (run last; replaces your session)
├── config/, admin/, app/   app controls, the admin area, in-app updates
├── accounts/               list, add, change, count as savings, archive, reorder, net worth, delete
│   └── errors/             invalid input, not found, foreign origin, signed out
├── settings/               read and change currency, time zone, week start, take-home pay and split
├── categories/             list, add, rename, bucket, plan setup (many buckets), archive
├── transactions/           add, read, change, search, delete, undo
├── overview/               the Overview screen in one request
├── budgets/                add, list a month, change, delete, undo
├── plan/                   the money plan: left to spend, split, breakdown (ADR 0036)
├── review/                 send captured messages, confirm, resolve, discard
├── notifications/          the inbox: list, unread, read, read all, delete, settings, push devices and test push (ADR 0038)
└── captures/               re-read waiting messages with a newer parser
```

## Rules for keeping it in shape

- **Every new endpoint gets a request here in the same commit**, in the folder named after its module.
- One request per file, kebab-case file name, `info.seq` in the order a person would run them.
- Each request has a `docs` block (what it does, auth needed, notable errors) and a `tests` script (status plus the response's key properties).
- Each endpoint gets its error cases too (in `<feature>/errors/`), asserting status and `code` (ADR 0016).
- Checks every response needs (no session token, error shape) live once in `opencollection.yml`'s tests, which run after every request. Don't repeat them per request.
- Folders get a `docs` block in `folder.yml`.
- URLs use `{{baseUrl}}`; never hard-code a host.
- No secrets in any committed file: environments read them from `bruno/.env` as `{{process.env.NAME}}`. Add new names to `.env.sample`.
- Requests that change state undo it (see `change-password-back`), so folders can run repeatedly.

## Why the Origin header

Better Auth rejects POSTs whose `Origin` doesn't match `BETTER_AUTH_URL` (CSRF protection). Browsers send it automatically; Bruno doesn't, so `opencollection.yml` adds it from the environment's `origin`.
