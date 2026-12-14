import { useEffect, useState } from "react";

/** The current time, refreshed every `ms` (so "3 min ago" keeps moving without a request). */
export function useNow(ms = 30_000): number {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), ms);
    return () => clearInterval(timer);
  }, [ms]);
  return now;
}
