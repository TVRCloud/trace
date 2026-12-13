import { z } from "zod";
import { NOTIFICATION_KINDS } from "./notifications";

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
