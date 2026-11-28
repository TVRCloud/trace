/**
 * A path that is safe to log. Some auth routes carry a secret in the path
 * itself (Better Auth's GET /reset-password/<token>, OAuth callbacks), so any
 * segment after those prefixes becomes a placeholder, and anything that looks
 * like a token (long, high-entropy) is masked wherever it appears. Query
 * strings are never part of it.
 */
const SECRET_PATH_PREFIXES = /^(\/api\/auth\/(?:reset-password|verify-email|magic-link|callback|oauth2\/callback|one-time-token))\/.+$/;
const TOKEN_LIKE = /^[A-Za-z0-9_-]{20,}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function safePath(path: string): string {
  const clean = path.split("?")[0]!;
  const prefixed = SECRET_PATH_PREFIXES.exec(clean);
  if (prefixed) return `${prefixed[1]}/:token`;
  // Record ids (UUIDv7) are fine to log; other long opaque segments are not.
  return clean
    .split("/")
    .map((segment) => (TOKEN_LIKE.test(segment) && !UUID.test(segment) ? ":token" : segment))
    .join("/");
}
