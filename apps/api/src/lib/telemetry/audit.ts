/**
 * The important moments in an account's life, logged as audit events
 * (ADR 0019): who (user id), what (event), whether it worked (outcome), from
 * which app. No email, password or IP address is logged.
 */
const AUTH_EVENTS: Record<string, string> = {
  "/api/auth/sign-up/email": "auth.sign_up",
  "/api/auth/sign-in/email": "auth.sign_in",
  "/api/auth/sign-out": "auth.sign_out",
  "/api/auth/change-password": "auth.password_change",
  "/api/auth/reset-password": "auth.password_reset",
  "/api/auth/revoke-session": "auth.session_revoke",
  "/api/auth/revoke-sessions": "auth.sessions_revoke_all",
  "/api/auth/revoke-other-sessions": "auth.sessions_revoke_others",
  "/api/auth/update-user": "auth.profile_update",
  "/api/auth/delete-user": "auth.account_delete",
  "/api/auth/admin/step-up": "admin.step_up_request",
};

export type AuditEvent = { event: string; outcome: "success" | "failure"; level: "info" | "warn" };

/** The audit event for an auth call, or null for calls that aren't one (get-session, check-email). */
export function auditEventFor(path: string, method: string, status: number): AuditEvent | null {
  if (method !== "POST") return null;
  const event = AUTH_EVENTS[path];
  if (!event) return null;
  const ok = status < 400;
  return { event, outcome: ok ? "success" : "failure", level: ok ? "info" : "warn" };
}
