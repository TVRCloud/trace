import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { describeError } from "@/lib/api-error";
import { sendAnnouncement } from "../api/admin-api";
import { sentText } from "../utils/announcement";

/** Sends one message. On success: a toast with the count, the lists refresh. `onSent` gets the new message's id (close the panel, show it). */
export function useSendAnnouncement(onSent: (sent: { id: string; recipients: number }) => void) {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: sendAnnouncement,
    onSuccess: (sent) => {
      toast.success(sentText(sent.recipients));
      onSent(sent);
      return Promise.all([queryClient.invalidateQueries({ queryKey: ["admin", "announcements"] }), queryClient.invalidateQueries({ queryKey: ["admin", "audit"] })]);
    },
    onError: (error) => toast.error(describeError(error, "send the message")),
  });
}
