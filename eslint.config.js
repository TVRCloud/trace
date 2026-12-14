import { readdirSync } from "node:fs";
import { join } from "node:path";
import js from "@eslint/js";
import checkFile from "eslint-plugin-check-file";
import tseslint from "typescript-eslint";

// Folder structure rules (docs/guidelines/structure.md, ADR 0018), for both apps:
// shared code → features → routes. Features never import each other, shared
// code never imports features or routes, and names are kebab-case.

const APPS = ["web"];
const SHARED_DIRS = ["components", "hooks", "lib", "utils", "config", "types", "theme"];

const featuresOf = (app) => {
  try {
    return readdirSync(join(import.meta.dirname, `apps/${app}/src/features`), { withFileTypes: true })
      .filter((d) => d.isDirectory())
      .map((d) => d.name);
  } catch {
    return [];
  }
};

// apps/api: lib/ and shared packages are open to every module. A module imports another module only through
// the explicit allow-list below (the file, not the folder), so base modules (settings, transactions, budgets,
// captures) never reach up into the modules that compose them. Tests may compose anything.
const API_MODULE_IMPORTS = {
  // An admin send pushes its own announcement at once (notifications.push, scoped to that announcement); its preview
  // applies the send step's own quiet-hours and daily-cap rules (notifications.push-plan, pure functions).
  admin: ["notifications/notifications.push", "notifications/notifications.push-plan"],
  insights: ["plan/plan.service", "settings/settings.service"],
  overview: ["accounts/accounts.reads", "notifications/notifications.service", "plan/plan.service", "recurring/recurring.service", "review/review.service", "settings/settings.service", "transactions/transactions.service"],
  plan: ["budgets/budgets.service", "settings/settings.service"],
  recurring: ["settings/settings.service", "transactions/transactions.service"],
  review: ["captures/capture-decision", "captures/captures.service", "captures/captures.utils", "transactions/transactions.service"],
};

const apiModules = () => {
  try {
    return readdirSync(join(import.meta.dirname, "apps/api/src/modules"), { withFileTypes: true })
      .filter((d) => d.isDirectory())
      .map((d) => d.name);
  } catch {
    return [];
  }
};

/** Escapes every regex metacharacter (backslash included) so a path matches only itself. */
const escapeRegex = (text) => text.replace(/[\\^$.*+?()[\]{}|/]/g, "\\$&");

const apiModuleRules = [
  ...apiModules().map((name) => {
    const allowed = (API_MODULE_IMPORTS[name] ?? []).map(escapeRegex).join("|");
    return {
      files: [`apps/api/src/modules/${name}/**/*.ts`],
      ignores: ["**/*.test.ts"],
      rules: {
        "no-restricted-imports": [
          "error",
          {
            patterns: [
              {
                // "../other-module/file" is a module import; "../../lib/x" is not.
                regex: allowed ? `^\\.\\./(?!\\.\\./)(?!(?:${allowed})$)[^/]+/` : "^\\.\\./(?!\\.\\./)[^/]+/",
                message: `modules/${name} may import another module only through API_MODULE_IMPORTS in eslint.config.js (docs/guidelines/structure.md). Move shared code to lib/ or packages/shared.`,
              },
              {
                // The same module import written from any depth: "../../modules/other/file".
                regex: allowed ? `^(?:\\.\\./)+modules/(?!${name}/)(?!(?:${allowed})$)` : `^(?:\\.\\./)+modules/(?!${name}/)`,
                message: `modules/${name} may import another module only through API_MODULE_IMPORTS in eslint.config.js (docs/guidelines/structure.md).`,
              },
              { regex: "^(\\.\\./)+(index|jobs)(/|$)", message: "Modules can't import the app entry or the cron jobs." },
            ],
          },
        ],
      },
    };
  }),
  // lib/ is below the modules.
  {
    files: ["apps/api/src/lib/**/*.ts"],
    ignores: ["**/*.test.ts"],
    rules: {
      "no-restricted-imports": ["error", { patterns: [{ regex: "(^|/)modules/", message: "lib/ can't import modules (docs/guidelines/structure.md)." }] }],
    },
  },
];

const layerRules = APPS.flatMap((app) => [
  // Shared layer: usable by everything, imports nothing above it.
  {
    files: SHARED_DIRS.map((dir) => `apps/${app}/src/${dir}/**/*.{ts,tsx}`),
    rules: {
      "no-restricted-imports": [
        "error",
        {
          patterns: [
            { group: ["@/features/*", "@/app/*", "@/routes/*"], message: "Shared code can't depend on features or routes (docs/guidelines/structure.md)." },
          ],
        },
      ],
    },
  },
  // Each feature: only itself and the shared layer. Compose features in routes.
  ...featuresOf(app).map((feature) => ({
    files: [`apps/${app}/src/features/${feature}/**/*.{ts,tsx}`],
    rules: {
      "no-restricted-imports": [
        "error",
        {
          patterns: [
            {
              group: ["@/features/*", `!@/features/${feature}`, `!@/features/${feature}/**`],
              message: "Features don't import each other. Compose them in a route, or move the shared part to components/, hooks/, lib/ or utils/.",
            },
            { group: ["@/app/*", "@/routes/*"], message: "Features can't depend on routes (docs/guidelines/structure.md)." },
            { regex: "^\\.\\./\\.\\./", message: "Use @/ for anything outside this feature folder." },
          ],
        },
      ],
    },
  })),
]);

export default tseslint.config(
  {
    ignores: [
      "**/node_modules",
      "**/dist",
      "**/build",
      "**/.wrangler",
      "apps/mobile",
      "apps/api/worker-configuration.d.ts",
      "**/routeTree.gen.ts",
    ],
  },
  js.configs.recommended,
  tseslint.configs.recommended,
  {
    // Node scripts (plain .mjs) run outside the browser: give them the few Node globals they use.
    files: ["**/scripts/**/*.mjs"],
    languageOptions: { globals: { URL: "readonly", console: "readonly" } },
  },
  {
    rules: {
      // A leading underscore marks a parameter or variable as intentionally unused.
      "@typescript-eslint/no-unused-vars": [
        "error",
        { argsIgnorePattern: "^_", varsIgnorePattern: "^_", caughtErrorsIgnorePattern: "^_" },
      ],
    },
  },
  // Keep files small and focused: split a file that grows past this.
  {
    files: ["apps/*/src/**/*.{ts,tsx}", "packages/*/src/**/*.{ts,tsx}"],
    ignores: ["**/*.test.ts", "apps/web/src/components/ui/**"],
    rules: { "max-lines": ["warn", { max: 250, skipBlankLines: false, skipComments: false }] },
  },
  // kebab-case file and folder names. Router files keep their framework names
  // (__root.tsx, _app.tsx, _layout.tsx), so routes/ and app/ routes are exempt.
  {
    files: [
      ...APPS.flatMap((app) => [...SHARED_DIRS, "features"].map((dir) => `apps/${app}/src/${dir}/**/*.{ts,tsx}`)),
      "apps/api/src/**/*.ts",
      "packages/*/src/**/*.ts",
    ],
    plugins: { "check-file": checkFile },
    rules: {
      "check-file/filename-naming-convention": ["error", { "**/*.{ts,tsx}": "KEBAB_CASE" }, { ignoreMiddleExtensions: true }],
      "check-file/folder-naming-convention": ["error", { "**/": "KEBAB_CASE" }],
    },
  },
  ...layerRules,
  ...apiModuleRules,
);
