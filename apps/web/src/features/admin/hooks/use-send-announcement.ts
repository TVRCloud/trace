import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { describeError } from "@/lib/api-error";
import { sendAnnouncement } from "../api/admin-api";
import { sentText } from "../utils/announcement";

/** Sends one message. On success: a toast with the count, the history and audience refresh. `onSent` clears the form. */
export function useSendAnnouncement(onSent: () => void) {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: sendAnnouncement,
    onSuccess: ({ recipients }) => {
      toast.success(sentText(recipients));
      onSent();
      void queryClient.invalidateQueries({ queryKey: ["admin", "announcements"] });
      void queryClient.invalidateQueries({ queryKey: ["admin", "audit"] });
    },
    onError: (error) => toast.error(describeError(error, "send the message")),
  });
}
