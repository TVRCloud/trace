import { z } from "zod";
import { ANNOUNCEMENT_ROUTES, NOTIFICATION_KINDS } from "./notifications";

// The notifications request shapes (zod). Constants, types and rules live in notifications.ts.

const minuteOfDay = z.number().int("Pick a time.").min(0, "Pick a time.").max(1439, "Pick a time.");

export const listNotificationsSchema = z.object({
  cursor: z.string().max(200).optional(),
});
export type ListNotificationsQuery = z.input<typeof listNotificationsSchema>;

export const updateNotificationSettingsSchema = z
  .object({
    /** Only the kinds sent change. */
    enabled: z.partialRecord(z.enum(NOTIFICATION_KINDS), z.boolean()).refine((v) => Object.keys(v).length > 0, "Send at least one switch."),
    quietStart: minuteOfDay,
    quietEnd: minuteOfDay,
    showAmounts: z.boolean(),
  })
  .partial()
  .refine((v) => Object.keys(v).length > 0, "Send at least one change.");
export type UpdateNotificationSettingsInput = z.infer<typeof updateNotificationSettingsSchema>;

/** The longest FCM registration token we accept (real ones are about 160 characters). */
export const PUSH_TOKEN_MAX = 4096;
export const PUSH_LABEL_MAX = 60;

/** Register or refresh this device for push. Only `fcm` for now; `webpush` comes with release 3. */
export const registerEndpointSchema = z.object({
  kind: z.literal("fcm"),
  token: z.string().trim().min(1, "A push token is needed.").max(PUSH_TOKEN_MAX, "That push token is too long."),
  label: z.string().trim().max(PUSH_LABEL_MAX, "Keep the name under 60 characters.").optional(),
});
export type RegisterEndpointInput = z.input<typeof registerEndpointSchema>;

// ---------------------------------------------------------------- admin announcements

export const ANNOUNCEMENT_TITLE_MAX = 80;
export const ANNOUNCEMENT_BODY_MAX = 300;
export const ANNOUNCEMENT_USERS_MAX = 500;
// Plain text only: no control characters (tabs and line breaks included), so it shows the same in a push and the inbox.
const noControls = (text: string) => ![...text].some((ch) => {
  const code = ch.charCodeAt(0);
  return code <= 0x1f || (code >= 0x7f && code <= 0x9f);
});

const announcementUserIds = z
  .array(z.string().min(1).max(100))
  .min(1, "Pick at least one person.")
  .max(ANNOUNCEMENT_USERS_MAX, "Pick at most 500 people.")
  .refine((ids) => new Set(ids).size === ids.length, "Each person once.")
  .optional();

export const createAnnouncementSchema = z
  .object({
    title: z.string().trim().min(1, "Add a title.").max(ANNOUNCEMENT_TITLE_MAX, "Keep the title under 80 characters.").refine(noControls, "Use plain text."),
    body: z.string().trim().min(1, "Add a message.").max(ANNOUNCEMENT_BODY_MAX, "Keep the message under 300 characters.").refine(noControls, "Use plain text."),
    /** An app route from ANNOUNCEMENT_LINKS; null (or left out) opens the inbox. */
    link: z.string().refine((v) => ANNOUNCEMENT_ROUTES.includes(v as never), "Pick one of the screens in the list.").nullable().default(null),
    audience: z.enum(["all", "users"]),
    /** Push ignores quiet hours for this one (the person's switch and the daily cap still apply). For things that cannot wait until morning. */
    urgent: z.boolean().default(false),
    userIds: announcementUserIds,
  })
  .superRefine((v, ctx) => {
    if (v.audience === "users" && !v.userIds) ctx.addIssue({ code: "custom", path: ["userIds"], message: "Pick the people to send it to." });
    if (v.audience === "all" && v.userIds) ctx.addIssue({ code: "custom", path: ["userIds"], message: "Leave this out when sending to everyone." });
  });
export type CreateAnnouncementInput = z.input<typeof createAnnouncementSchema>;

/** The preview of a send: who it would reach and when, with the same audience rules as the send. Nothing is written. */
export const previewAnnouncementSchema = z
  .object({
    audience: z.enum(["all", "users"]),
    urgent: z.boolean().default(false),
    userIds: announcementUserIds,
  })
  .superRefine((v, ctx) => {
    if (v.audience === "users" && !v.userIds) ctx.addIssue({ code: "custom", path: ["userIds"], message: "Pick the people to send it to." });
    if (v.audience === "all" && v.userIds) ctx.addIssue({ code: "custom", path: ["userIds"], message: "Leave this out when sending to everyone." });
  });
export type PreviewAnnouncementInput = z.input<typeof previewAnnouncementSchema>;
