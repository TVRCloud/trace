# 0017. Shared design tokens and the UI stack

- Status: Accepted
- Date: 2026-11-28

## Context

The owner wants the web app redesigned to match the mobile app's look. The mobile app keeps the original Flutter app's layouts and flows. The original app has a mature design system, "Graphite" (`expense-tracker-mobile/lib/theme` and `expense-tracker-mobile/docs/design-system.md`):
- a near-black or soft-grey page, and a monochrome primary;
- one warm ember accent;
- Bricolage Grotesque for titles and figures, Inter for text;
- Apple-style radii and a 4pt grid;
- a 4.5:1 contrast rule in both themes.

Web and mobile must not drift apart.

## Decision

- **`packages/ui-tokens`** is the single source for colour roles (light and dark), fixed colours, the hero card, row colours, radii, spacing, sizes, breakpoints, fonts, the type scale, `moneyStyle` and motion. It's ported value for value from the Flutter tokens.
  - Web reads the generated `tokens.css` (CSS variables). It's built by `pnpm --filter @trace/ui-tokens gen`, and a test fails while the file is out of date.
  - Mobile imports the TypeScript directly.
  - `css.test.ts` also ports the contrast test: every text and surface pair must reach 4.5:1 in both themes.
- **Web:**
  - Tailwind v4 + shadcn. shadcn's role variables map onto the tokens in `apps/web/src/index.css`, so stock components land on Graphite.
  - Buttons are pills with a monochrome primary; the ember accent is text only (`text-link`).
  - Fonts are self-hosted through Fontsource variable builds (Inter `wght`, Bricolage `opsz`), with no font CDN. `unicode-range` means only the subsets a page uses are downloaded.
  - Theme: system, light or dark, applied by an inline script in `index.html` before first paint, then by `src/app/theme.ts`. We don't use `next-themes`, which targets Next.js.
- **Mobile:**
  - Plain React Native `StyleSheet` with the shared tokens.
  - Not NativeWind: its Tailwind v4 version (v5) is a release candidate tested up to Expo 57, and we're on 58.
  - Fonts are the original TTFs, embedded with the `expo-font` config plugin.
- **Forms (both):**
  - react-hook-form + zod.
  - The rules (`signInSchema`, `signUpSchema`, password 10–128 characters, matching the server) and the error-to-message mapping (`authFormErrors`) live in `@trace/shared`, so both apps say the same thing.
- **Web auth:**
  - Better Auth's React client, loaded only with the forms and the app.
  - The session is read with a plain `fetch` into TanStack Query (`sessionQuery`), so the landing page's first bundle doesn't carry the auth client.
  - Guards: the pathless `_auth` layout (signed-in users skip sign-in) and the `_app` layout (redirects to `/sign-in?redirect=`, same-site paths only).

## Consequences

- One place to change a colour or radius, and both apps follow. Web needs the regenerate step, which CI enforces through the test.
- The landing page's first load is about 130 KB gzip (budget 150 KB, performance.md). Toasts, forms and the auth client load later.
- Raw colours belong in `packages/ui-tokens` only. A one-off decorative value in a component (for example a glow mix) must come from token variables.
- Revisit NativeWind once v5 is stable and verified on our Expo SDK.

Sources:
- [NativeWind v5](https://www.nativewind.dev/v5)
- [Expo fonts](https://docs.expo.dev/develop/user-interface/fonts/)
- [shadcn forms](https://ui.shadcn.com/docs/forms)
- [TanStack Router authenticated routes](https://tanstack.com/router/latest/docs/framework/react/guide/authenticated-routes)
- [Fontsource](https://fontsource.org/)
