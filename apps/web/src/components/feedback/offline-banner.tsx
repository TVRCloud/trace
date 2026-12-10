import { CloudOff, Wifi } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { useOnline } from "@/hooks/use-online";
import { api } from "@/lib/api-client";
import { request } from "@/lib/request";

/** How often to check whether the API answers again while the browser claims to be online. */
const PROBE_MS = 15_000;

/**
 * A persistent, non-blocking line at the top while Trace can't reach the API
 * (states.md section 4). It says what still works; after reconnecting it
 * reads "Back online" for 3 s. role=status: polite, never takes focus.
 */
export function OfflineBanner() {
  const online = useOnline();
  const wasOffline = useRef(false);
  const [back, setBack] = useState(false);

  // A failed request marked Trace offline; the browser may never fire "online", so ask the cheap health check now and then.
  useEffect(() => {
    if (online) return;
    const timer = setInterval(() => {
      if (navigator.onLine) void request(() => api.api.health.$get()).catch(() => undefined);
    }, PROBE_MS);
    return () => clearInterval(timer);
  }, [online]);

  useEffect(() => {
    if (!online) {
      wasOffline.current = true;
      setBack(false);
      return;
    }
    if (!wasOffline.current) return;
    wasOffline.current = false;
    setBack(true);
    const timer = setTimeout(() => setBack(false), 3000);
    return () => clearTimeout(timer);
  }, [online]);

  return (
    <div role="status" className="empty:hidden">
      {!online ? (
        <p className="mb-3 flex items-center gap-2.5 rounded-md bg-card2 px-3.5 py-2.5 text-body-sm text-ink">
          <CloudOff className="size-4.5 shrink-0 text-ink2" aria-hidden="true" />
          You're offline. Showing saved data.
        </p>
      ) : back ? (
        <p className="mb-3 flex items-center gap-2.5 rounded-md bg-card2 px-3.5 py-2.5 text-body-sm text-ink">
          <Wifi className="size-4.5 shrink-0 text-ink2" aria-hidden="true" />
          Back online
        </p>
      ) : null}
    </div>
  );
}
