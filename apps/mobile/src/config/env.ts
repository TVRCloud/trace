import { z } from "zod";

// Public build-time settings (EXPO_PUBLIC_*), checked once at startup so a
// missing or malformed value fails loudly instead of as a confusing network error.
const schema = z.object({
  EXPO_PUBLIC_API_URL: z.url("EXPO_PUBLIC_API_URL must be the api Worker's URL (apps/mobile/.env)"),
});

const parsed = schema.parse({ EXPO_PUBLIC_API_URL: process.env.EXPO_PUBLIC_API_URL });

export const env = { apiUrl: parsed.EXPO_PUBLIC_API_URL };
