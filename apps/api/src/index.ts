import { runScheduledJobs } from "./jobs";
import { apiHeaders, localOnly } from "./lib/api-headers";
import { createAuth } from "./lib/auth";
import { notFound, onError } from "./lib/errors";
import { createRouter } from "./lib/router";
import { fastGetSession, secureAuthResponse } from "./lib/session";
import { auditEventFor } from "./lib/telemetry/audit";
import { log } from "./lib/telemetry/log";
import { requestContext } from "./lib/telemetry/middleware";
import { accountsRoutes } from "./modules/accounts/accounts.routes";
import { adminAnnouncementsRoutes } from "./modules/admin/admin-announcements.routes";
import { adminDashboardRoutes } from "./modules/admin/admin-dashboard.routes";
import { adminRoutes } from "./modules/admin/admin.routes";
import { appUpdateRoutes } from "./modules/app-update/app-update.routes";
import { budgetsRoutes } from "./modules/budgets/budgets.routes";
import { capturesRoutes } from "./modules/captures/captures.routes";
import { categoriesRoutes } from "./modules/categories/categories.routes";
import { configRoutes } from "./modules/config/config.routes";
import { healthRoutes } from "./modules/health/health.routes";
import { insightsRoutes } from "./modules/insights/insights.routes";
import { recurringRoutes } from "./modules/recurring/recurring.routes";
import { notificationsRoutes } from "./modules/notifications/notifications.routes";
import { overviewRoutes } from "./modules/overview/overview.routes";
import { planRoutes } from "./modules/plan/plan.routes";
import { reviewRoutes } from "./modules/review/review.routes";
import { settingsRoutes } from "./modules/settings/settings.routes";
import { transactionsRoutes } from "./modules/transactions/transactions.routes";

// The `api` Worker (ADR 0011). Browsers reach it through the `app` Worker's
// service binding at /api; the mobile app calls it directly.
//
// Each feature lives in modules/<feature>/ and is mounted here with .route().
// Keep the chain in one expression so AppType carries every route's types
// to the typed client (packages/api-client).

const root = createRouter();
// Request id, client, user and the access log line for every request (ADR 0019).
root.use("*", requestContext);
// nosniff and no-store on every JSON answer.
root.use("*", apiHeaders);

export const app = root
  .basePath("/api")
  .route("/", healthRoutes)
  .route("/", configRoutes)
  .route("/", adminRoutes)
  .route("/", adminAnnouncementsRoutes)
  .route("/", adminDashboardRoutes)
  .route("/", appUpdateRoutes)
  .route("/", accountsRoutes)
  .route("/", settingsRoutes)
  .route("/", categoriesRoutes)
  .route("/", transactionsRoutes)
  .route("/", overviewRoutes)
  .route("/", budgetsRoutes)
  .route("/", planRoutes)
  .route("/", insightsRoutes)
  .route("/", recurringRoutes)
  .route("/", capturesRoutes)
  .route("/", reviewRoutes)
  .route("/", notificationsRoutes);

// Better Auth handles /auth/*. Session checks skip it when the signed cookie
// cache can answer (ADR 0014); responses are hardened on the way out (ADR 0015).
app.on(["GET", "POST"], "/auth/*", async (c) => {
  if (c.req.method === "GET" && c.req.path === "/api/auth/get-session") {
    const fast = await fastGetSession(c);
    if (fast) return fast;
  }
  const response = await secureAuthResponse(c.req.path, await createAuth(c.env).handler(c.req.raw));
  const audit = auditEventFor(c.req.path, c.req.method, response.status);
  if (audit) log(audit.level, audit.event, { outcome: audit.outcome, status: response.status });
  return response;
});

app.notFound(notFound);
app.onError(onError);

// The route map is for local development (Bruno, tests); production answers 404.
app.use("/openapi.json", localOnly);
app.doc("/openapi.json", {
  openapi: "3.1.0",
  info: { title: "Trace API", version: "0.0.0" },
});

export type AppType = typeof app;

// No `satisfies ExportedHandler`: Cloudflare's Request type clashes with the
// standard one when web and mobile type-check this file through api-client.
export default {
  fetch: app.fetch,
  scheduled: runScheduledJobs,
};

