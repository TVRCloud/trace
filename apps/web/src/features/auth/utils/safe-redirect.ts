// Where to go after sign-in. Only same-site paths are allowed: an attacker
// can't send someone to /sign-in?redirect=https://evil.example and have them
// land there after signing in (open redirect).
export function safeRedirect(value: unknown, fallback = "/overview"): string {
  if (typeof value !== "string" || !value.startsWith("/") || value.startsWith("//") || value.startsWith("/\\")) {
    return fallback;
  }
  return value;
}
