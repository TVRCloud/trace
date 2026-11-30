import { defineConfig } from "vitest/config";

// The golden export hook only does anything when EXPORT_GOLDEN is set (pnpm --filter @trace/sms-parser golden).
export default defineConfig({
  test: { setupFiles: ["./src/testing/golden-setup.ts"] },
});
