import { Suspense, lazy } from "react";
import { useSessionExpired } from "@/lib/session-expired";

// The dialog brings the auth client: loaded only when a session runs out.
const SessionExpiredDialog = lazy(() => import("./session-expired-dialog").then((m) => ({ default: m.SessionExpiredDialog })));

/** Opens the sign-in dialog when a request finds the session gone (lib/session-expired.ts). */
export function SessionExpiredGate({ email }: { email: string | null }) {
  const expired = useSessionExpired();
  if (!expired) return null;
  return (
    <Suspense>
      <SessionExpiredDialog email={email} />
    </Suspense>
  );
}
