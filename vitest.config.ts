import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    projects: [
      "packages/*",
      "apps/api",
      "apps/web",
      // Mobile has no Vite config: run its pure-function tests (utils/, hooks without RN) in Node.
      {
        resolve: { alias: { "@": fileURLToPath(new URL("./apps/mobile/src", import.meta.url)) } },
        test: { name: "mobile", root: "apps/mobile", include: ["src/**/*.test.ts"], environment: "node" },
      },
    ],
    passWithNoTests: true,
  },
});
