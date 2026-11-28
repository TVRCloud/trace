import { usePathname } from "expo-router";
import { useEffect } from "react";
import { reporter } from "@/lib/telemetry/reporter";

/**
 * Keeps the error reporter's context current (ADR 0019): the signed-in
 * user's id (never email or name) and the screen path, with a breadcrumb per
 * navigation so a report shows how the person got there.
 */
export function useTelemetry(userId: string | null) {
  const pathname = usePathname();
  useEffect(() => reporter.setUser(userId), [userId]);
  useEffect(() => {
    reporter.setRoute(pathname);
    reporter.breadcrumb("navigation", { to: pathname });
  }, [pathname]);
}
