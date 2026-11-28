import { readdirSync } from "node:fs";
import js from "@eslint/js";
import checkFile from "eslint-plugin-check-file";
import tseslint from "typescript-eslint";

// Folder structure rules (docs/guidelines/structure.md, ADR 0018), for both apps:
// shared code → features → routes. Features never import each other, shared
// code never imports features or routes, and names are kebab-case.

const APPS = ["web", "mobile"];
const SHARED_DIRS = ["components", "hooks", "lib", "utils", "config", "types", "theme"];

const featuresOf = (app) => {
  try {
    return readdirSync(`apps/${app}/src/features`, { withFileTypes: true })
      .filter((d) => d.isDirectory())
      .map((d) => d.name);
  } catch {
    return [];
  }
};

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
      "**/.wrangler",
      "**/.expo",
      "apps/mobile/android",
      "apps/mobile/ios",
      "apps/api/worker-configuration.d.ts",
      "**/routeTree.gen.ts",
    ],
  },
  js.configs.recommended,
  tseslint.configs.recommended,
  {
    rules: {
      // A leading underscore marks a parameter or variable as intentionally unused.
      "@typescript-eslint/no-unused-vars": [
        "error",
        { argsIgnorePattern: "^_", varsIgnorePattern: "^_", caughtErrorsIgnorePattern: "^_" },
      ],
    },
  },
  // React Native loads asset files (fonts, images) with require().
  {
    files: ["apps/mobile/src/**/*.{ts,tsx}"],
    rules: { "@typescript-eslint/no-require-imports": "off" },
  },
  {
    // Expo config plugins run in Node as CommonJS (app.json loads them by path).
    files: ["apps/mobile/plugins/**/*.js"],
    languageOptions: { sourceType: "commonjs", globals: { require: "readonly", module: "writable" } },
    rules: { "@typescript-eslint/no-require-imports": "off" },
  },
  // Keep files small and focused: split a file that grows past this.
  {
    files: ["apps/*/src/**/*.{ts,tsx}", "packages/*/src/**/*.{ts,tsx}"],
    ignores: ["**/*.test.ts", "apps/web/src/components/ui/**"],
    rules: { "max-lines": ["warn", { max: 250, skipBlankLines: true, skipComments: true }] },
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
);
