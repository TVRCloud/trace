# Contributing to Trace

Thanks for helping. Trace is a personal finance app for India, and contributions of any size are welcome: bug reports, bank messages it reads wrongly, docs, fixes and features.

Be kind and assume good intent. Comments that attack or harass people are removed.

## Ways to help

- **Report a bug or a bank message Trace misread:** open an [issue](https://github.com/TVRCloud/trace/issues/new/choose). Issues are public, so replace real balances, account and card numbers, UPI ids, phone numbers and names first.
- **Fix something small** (a bug, a typo, a doc): send a pull request directly.
- **Build a feature or change how something works:** open or comment on an issue first and wait for a yes, so your work isn't wasted. [docs/features.md](docs/features.md) shows what is planned and what was dropped on purpose.
- **Security problem:** report it privately, see [SECURITY.md](SECURITY.md). Never open an issue for one.

## Set up

You need Git, Node 24 or later and pnpm (`corepack enable pnpm`; the version comes from `package.json`). You don't need a Cloudflare account or any key from the maintainer.

```sh
# Fork the repo on GitHub, then:
git clone https://github.com/<you>/trace.git
cd trace
git switch develop
pnpm install

# Your own throwaway values for local sign-in
export BETTER_AUTH_SECRET="$(openssl rand -hex 32)"
export BETTER_AUTH_URL="http://localhost:5173"
pnpm dev --env-mode=loose
```

Open http://localhost:5173 and sign up with any made-up email. The data lives in a local database on your computer.

- `--env-mode=loose` is needed: without it Turborepo hides the two values from the API, and every sign-in fails with "Something went wrong".
- A `DECRYPTION_FAILED` line at start-up is expected. The committed env files are encrypted for the maintainer, and nothing local needs the rest of them.
- Emails aren't sent locally.
- Set the two values again in each new terminal. A new secret signs you out.
- On Windows, use WSL.

**Android app:** you also need Flutter 3.47 and JDK 17 or later. With the API running, start an emulator, then:

```sh
cd apps/mobile
flutter pub get
flutter run --dart-define=API_URL=http://10.0.2.2:8787
```

Without `API_URL` the app talks to the live service, so always pass it. More in [apps/mobile/CONTRIBUTING.md](apps/mobile/CONTRIBUTING.md).

## Make a change

1. Branch from `develop`, for example `fix/plan-month-total`.
2. Read the [guideline](docs/guidelines/README.md) that matches: [structure](docs/guidelines/structure.md) for where code goes, [coding](docs/guidelines/coding.md) for how it's written, [design](docs/guidelines/design.md) and [states](docs/guidelines/states.md) for screens. For speed, see [performance](docs/performance.md).
3. Add or update tests, and update the docs that describe what you changed:

   | You changed | Also update |
   |---|---|
   | A feature | [docs/features.md](docs/features.md) |
   | The database schema | A new migration and [docs/database.md](docs/database.md) ([steps](docs/conventions.md#database-changes)) |
   | An API endpoint | Its request in [bruno/](bruno/README.md) |
   | The bank message parser | The golden file and the Kotlin copy ([steps](packages/sms-parser/README.md#kotlin-port-and-the-golden-file)) |

4. Run the checks:

   ```sh
   pnpm check                                                            # env files, lint, types, tests
   (cd packages/sms-parser-kotlin && ./gradlew test)                     # parser changes
   (cd apps/mobile && flutter analyze && flutter test --exclude-tags goldens)   # Android changes
   ```

A few rules that are easy to miss:

- Money is a whole number of paise, never a decimal.
- Every database query is limited to the signed-in user.
- Message text never leaves the phone and is never logged.
- Trace runs on Cloudflare's free plan, so each request has 10 ms of CPU time.
- Never commit a secret or a plaintext env value.

`docs/progress.md`, `docs/handover.md` and the `CLAUDE.md` files are the maintainer's working notes. They're useful background, and you don't need to update `progress.md` or `handover.md`.

## Open a pull request

- Send it to **`develop`**, not `main`. GitHub picks `main` by default, so change the base branch.
- Use [Conventional Commits](https://www.conventionalcommits.org/) for commits and the title, such as `fix(web): keep the month when going back`. The type decides the next version number, and every commit is kept.
- Keep it to one topic, and add light and dark screenshots for anything visible.
- The checks run on the pull request. On your first one, a maintainer may have to start them.

The maintainer reviews and merges. Merged work collects on `develop` and goes live with the next release, when `develop` is merged into `main` ([conventions](docs/conventions.md)).

## License

Trace is under the [MIT License](LICENSE). By contributing, you agree that your contribution is under it too.
