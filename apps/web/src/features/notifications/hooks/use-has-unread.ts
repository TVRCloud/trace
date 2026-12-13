import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect } from "react";
import { unreadQuery } from "../api/notifications-api";

/**
 * Whether the bell shows its dot. `fromOverview` is the flag Home's overview carries (undefined until it has loaded):
 * it seeds the small unread read, so Home needs no extra request. Anywhere else the unread read runs once, stays
 * fresh five minutes and refreshes when the window gets focus; no request per navigation.
 */
export function useHasUnread({ fromOverview, overviewFetching }: { fromOverview: boolean | undefined; overviewFetching: boolean }): boolean {
  const queryClient = useQueryClient();
  useEffect(() => {
    if (fromOverview !== undefined) queryClient.setQueryData(unreadQuery.queryKey, { hasUnread: fromOverview });
  }, [queryClient, fromOverview]);
  // Wait for an overview that is on its way: it answers the same question.
  const unread = useQuery({ ...unreadQuery, enabled: !overviewFetching });
  return unread.data?.hasUnread ?? fromOverview ?? false;
}
