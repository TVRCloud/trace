import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { UpdateNotificationSettingsInput } from "@trace/shared/notifications";
import { toast } from "sonner";
import { conflictCurrent, describeError } from "@/lib/api-error";
import { notificationSettingsQuery, saveNotificationSettings } from "../api/notifications-api";
import { NOTIFICATION_CHANGED_TEXT } from "../utils/notification-switches";

/** Saves switches (X-Base-Updated-At). A change made on another device is not overwritten: the latest is shown, with a note. */
export function useSaveNotificationSettings() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (input: UpdateNotificationSettingsInput) => saveNotificationSettings(queryClient, input),
    onSuccess: (settings) => queryClient.setQueryData(notificationSettingsQuery.queryKey, settings),
    onError: (error) => {
      // 401: the sign-in dialog handles it and sends the save again.
      if ((error as { status?: number }).status === 401) return;
      if (conflictCurrent(error)) toast.message(NOTIFICATION_CHANGED_TEXT);
      else toast.error(describeError(error, "save your notification settings"));
    },
  });
}
