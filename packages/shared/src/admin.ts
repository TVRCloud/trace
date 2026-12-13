// Admin access (ADR 0021). A role maps to named permissions, and every admin
// route checks the permission it needs, not just the role, so a narrower role
// (e.g. read-only support) can be added later without touching routes.

export const ADMIN_PERMISSIONS = ["config.read", "config.write", "audit.read", "users.read", "notifications.send"] as const;
export type AdminPermission = (typeof ADMIN_PERMISSIONS)[number];

export const ROLES = ["user", "admin"] as const;
export type Role = (typeof ROLES)[number];

const ROLE_PERMISSIONS: Record<Role, readonly AdminPermission[]> = {
  user: [],
  admin: ADMIN_PERMISSIONS,
};

/** The permissions a role grants; an unknown role grants none (deny by default). */
export function permissionsFor(role: unknown): AdminPermission[] {
  return typeof role === "string" && Object.hasOwn(ROLE_PERMISSIONS, role) ? [...ROLE_PERMISSIONS[role as Role]] : [];
}

export function can(role: unknown, permission: AdminPermission): boolean {
  return permissionsFor(role).includes(permission);
}

/** Any admin permission at all: who may open the admin area. */
export function isAdminRole(role: unknown): boolean {
  return permissionsFor(role).length > 0;
}

/** Announcements one admin may send per hour. */
export const ADMIN_ANNOUNCEMENTS_PER_HOUR = 10;

/** Admin changes allowed per admin per minute. */
export const ADMIN_WRITES_PER_MINUTE = 30;

/** What the activity log records. */
export const AUDIT_ACTIONS = {
  "config.change": "Changed an app control",
  // Kept so older log entries still read well (password confirmation was removed).
  "step_up.success": "Confirmed their password",
  "step_up.failure": "Entered a wrong password",
  "users.view": "Viewed the user list",
  "announcement.send": "Sent an announcement",
} as const;
export type AuditAction = keyof typeof AUDIT_ACTIONS;
