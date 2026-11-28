import { z } from "zod";

// App controls (ADR 0020): settings an admin changes from the web app's
// Settings, which every client reads from GET /api/config. Each control is
// defined once here (allowed values, default, wording), so the API, the web
// admin screen and the apps agree. To add one: add it to APP_CONTROLS, give
// the apps a default behaviour, and it appears in the admin screen.

export const APP_CONTROLS = {
  auth_look: {
    label: "Mobile sign-in look",
    description: "How the Android sign-in and sign-up screens look. Applies the next time someone opens them.",
    schema: z.enum(["dark", "sheet"]),
    default: "dark",
    options: [
      { value: "dark", label: "Dark premium" },
      { value: "sheet", label: "Light with sheet" },
    ],
  },
  screenshots_allowed: {
    label: "Allow screenshots in the app",
    description: "When off, Android blocks screenshots and screen recording in Trace and hides it in the recent-apps view.",
    schema: z.boolean(),
    default: true,
    options: [
      { value: true, label: "Allowed" },
      { value: false, label: "Blocked" },
    ],
    /** Shown before switching to this value: it changes what every user can do. */
    confirm: { value: false, message: "Every user will be unable to take screenshots or record the screen in Trace." },
  },
} as const;

export type AppControlKey = keyof typeof APP_CONTROLS;
export type AppConfig = { [K in AppControlKey]: z.infer<(typeof APP_CONTROLS)[K]["schema"]> };

export const APP_CONTROL_KEYS = Object.keys(APP_CONTROLS) as AppControlKey[];

export const DEFAULT_APP_CONFIG = Object.fromEntries(APP_CONTROL_KEYS.map((k) => [k, APP_CONTROLS[k].default])) as AppConfig;

export function isAppControlKey(key: string): key is AppControlKey {
  return Object.hasOwn(APP_CONTROLS, key);
}

/**
 * Any stored or fetched values into a full, valid config: unknown keys are
 * dropped and missing or invalid values fall back to their defaults, so an
 * old app never breaks on a new control and a bad row never breaks the app.
 */
export function parseAppConfig(raw: unknown): AppConfig {
  const input = raw && typeof raw === "object" ? (raw as Record<string, unknown>) : {};
  const out = { ...DEFAULT_APP_CONFIG } as Record<string, unknown>;
  for (const key of APP_CONTROL_KEYS) {
    const parsed = APP_CONTROLS[key].schema.safeParse(input[key]);
    if (parsed.success) out[key] = parsed.data;
  }
  return out as AppConfig;
}

/** Validates one value for one control (admin updates). */
export function parseAppControlValue(key: AppControlKey, value: unknown) {
  return APP_CONTROLS[key].schema.safeParse(value);
}
