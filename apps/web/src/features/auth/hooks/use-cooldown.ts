import { useCallback, useEffect, useState } from "react";
import {
  COOLDOWN_OVER_ANNOUNCEMENT,
  cooldownAnnouncement,
  nextTickMs,
  readCooldownEnd,
  saveCooldownEnd,
  secondsLeft,
} from "../utils/cooldown";

export type Cooldown = {
  /** Whole seconds until another email can be asked for; 0 when it can be now. */
  secondsLeft: number;
  /** Starts (or restarts) the wait for `seconds`, saved under the current key. */
  start: (seconds: number) => void;
  /** For a polite live region: said once when a wait starts and once when it's over, never every second. */
  announcement: string;
};

/**
 * Counts down the wait before another account email (utils/cooldown.ts). `key`
 * is cooldownKey(kind, email), or null when there's no email yet; a saved wait
 * for that key is picked up, so a reload keeps counting.
 */
export function useCooldown(key: string | null): Cooldown {
  const [endsAt, setEndsAt] = useState<number | null>(null);
  const [now, setNow] = useState(() => Date.now());
  const [announcement, setAnnouncement] = useState("");

  // A new key (first render, a reload, another email typed): its saved wait, if any.
  useEffect(() => {
    const at = Date.now();
    setNow(at);
    setEndsAt(key ? readCooldownEnd(key, at) : null);
  }, [key]);

  // One tick per whole second, on the second, until the wait is over.
  useEffect(() => {
    if (endsAt === null) return;
    let timer: ReturnType<typeof setTimeout>;
    const tick = () => {
      const at = Date.now();
      setNow(at);
      if (at >= endsAt) {
        setEndsAt(null);
        setAnnouncement(COOLDOWN_OVER_ANNOUNCEMENT);
        return;
      }
      timer = setTimeout(tick, nextTickMs(endsAt, at));
    };
    timer = setTimeout(tick, nextTickMs(endsAt, Date.now()));
    return () => clearTimeout(timer);
  }, [endsAt]);

  const start = useCallback(
    (seconds: number) => {
      const at = Date.now();
      const end = at + seconds * 1000;
      if (key) saveCooldownEnd(key, end);
      setNow(at);
      setEndsAt(end);
      setAnnouncement(cooldownAnnouncement(seconds));
    },
    [key],
  );

  return { secondsLeft: secondsLeft(endsAt, now), start, announcement };
}
