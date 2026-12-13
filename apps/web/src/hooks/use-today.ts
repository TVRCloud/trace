import { useQuery } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { dayNow, msUntilNextDay } from "@/utils/today";

/**
 * Today (YYYY-MM-DD) in the person's settings time zone, not the device's (ADR 0036 follow-up: a phone abroad
 * still counts the day the way the plan does). Until settings arrive it is the default zone. Updates itself at
 * midnight in that zone and when the tab comes back to the front, so a page left open rolls over to the new day.
 */
export function useToday(): string {
  const zone = useQuery(settingsQuery).data?.timezone ?? FALLBACK_SETTINGS.timezone;
  const [today, setToday] = useState(() => dayNow(zone, FALLBACK_SETTINGS.timezone));

  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>;
    const check = () => {
      clearTimeout(timer);
      setToday(dayNow(zone, FALLBACK_SETTINGS.timezone));
      timer = setTimeout(check, msUntilNextDay(zone, new Date()));
    };
    const onVisible = () => {
      if (document.visibilityState === "visible") check();
    };
    check();
    document.addEventListener("visibilitychange", onVisible);
    return () => {
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", onVisible);
    };
  }, [zone]);

  return today;
}
