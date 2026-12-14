import { createRoute, z } from "@hono/zod-openapi";
import { createRouter } from "../../lib/router";
import { log } from "../../lib/telemetry/log";
import { type LatestRelease, newestInstallableRelease } from "./app-update.utils";

// In-app updates for the sideloaded Android app (ADR 0023). The repo is
// public, so the Worker reads its recent GitHub releases without a token, and
// Cloudflare caches GitHub's answer for 5 minutes (GitHub allows 60 anonymous
// calls an hour per IP; the cache keeps us far under it).

// The list, not /releases/latest: the newest release may be web-only and carry no APK.
const RELEASES_URL = "https://api.github.com/repos/TVRCloud/trace/releases?per_page=20";

const LatestSchema = z
  .object({
    version: z.string(),
    build: z.number(),
    notes: z.string().openapi({ description: "The whole release body (markdown), cut at 4000 characters" }),
    headline: z.string().openapi({ description: 'The ship headline, or "" when the release has none' }),
    highlights: z.array(z.string()).openapi({ description: "Up to 5 plain Features and Bug fixes bullets" }),
    moreCount: z.number().int().openapi({ description: "Bullets in the notes beyond the highlights" }),
    size: z.number(),
    sha256: z.string().nullable(),
    url: z.string(),
    publishedAt: z.string(),
  })
  .openapi("LatestRelease");

const getUpdate = createRoute({
  method: "get",
  path: "/app/update",
  summary: "The newest Android release that has an APK (public, cached 5 minutes)",
  responses: {
    200: {
      description: "The latest installable release, or null when there is none or GitHub can't be reached",
      content: { "application/json": { schema: z.object({ latest: LatestSchema.nullable() }) } },
    },
  },
});

async function fetchLatest(): Promise<LatestRelease | null> {
  try {
    const res = await fetch(RELEASES_URL, {
      headers: { accept: "application/vnd.github+json", "user-agent": "trace-api", "x-github-api-version": "2022-11-28" },
      cf: { cacheTtl: 300, cacheEverything: true },
    } as RequestInit);
    if (!res.ok) {
      log("warn", "app_update.github_error", { status: res.status });
      return null;
    }
    return newestInstallableRelease(await res.json());
  } catch (error) {
    log("warn", "app_update.github_unreachable", { error });
    return null;
  }
}

export const appUpdateRoutes = createRouter().openapi(getUpdate, async (c) => {
  // A failed check answers "no update" rather than an error: the app stays quiet.
  const latest = await fetchLatest();
  c.header("cache-control", "public, max-age=300");
  return c.json({ latest }, 200);
});
