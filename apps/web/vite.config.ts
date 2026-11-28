import path from "node:path";
import tailwindcss from "@tailwindcss/vite";
import { tanstackRouter } from "@tanstack/router-plugin/vite";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

// Tags error reports with the build: the commit in CI, "dev" locally.
const release = process.env.GITHUB_SHA?.slice(0, 7) ?? "dev";

export default defineConfig({
  define: { __APP_RELEASE__: JSON.stringify(release) },
  plugins: [
    // Must run before react(): generates src/routeTree.gen.ts from src/routes
    // and splits each route into its own chunk (performance rule 10).
    tanstackRouter({ target: "react", autoCodeSplitting: true }),
    react(),
    tailwindcss(),
  ],
  // Same origin as production: the web app calls /api, and Vite forwards it to wrangler dev.
  server: {
    proxy: { "/api": "http://localhost:8787" },
  },
  resolve: {
    alias: {
      "@": path.resolve(import.meta.dirname, "./src"),
    },
  },
});
