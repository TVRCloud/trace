import { NAME_SERVER_MAX } from "@trace/shared";

// Better Auth stores any name it is sent, as sent. Sign-up and profile edits go through this check first: the name
// is stored trimmed, and one over NAME_SERVER_MAX characters is refused (a script cannot store a huge name, which is
// shown on every screen and sent to every device).

const NAME_PATHS = new Set(["/sign-up/email", "/update-user"]);

/**
 * For sign-up and a profile edit that sends a name: `problem`, Better Auth's "[body.field] message" text for a name
 * over NAME_SERVER_MAX characters once trimmed (the API answers 400 VALIDATION_ERROR with an issue on `name`), or
 * `body`, the request body with the name trimmed, for the before hook to pass on. Null for anything else.
 */
export function checkName(path: string, body: unknown): { problem: string } | { body: Record<string, unknown> } | null {
  if (!NAME_PATHS.has(path) || !body || typeof body !== "object") return null;
  const fields = body as Record<string, unknown>;
  if (typeof fields.name !== "string") return null;
  const name = fields.name.trim();
  if (name.length > NAME_SERVER_MAX) return { problem: `[body.name] Keep it under ${NAME_SERVER_MAX} characters.` };
  return { body: { ...fields, name } };
}
