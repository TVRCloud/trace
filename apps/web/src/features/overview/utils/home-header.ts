/** The hour (0 to 23) in a time zone; a zone this browser can't read gives the fallback zone's hour. */
export function hourIn(timeZone: string, fallbackZone: string, now = new Date()): number {
  for (const zone of [timeZone, fallbackZone]) {
    try {
      const part = new Intl.DateTimeFormat("en-GB", { timeZone: zone, hour: "numeric", hourCycle: "h23" }).formatToParts(now).find((p) => p.type === "hour");
      if (part) return Number(part.value) % 24;
    } catch {
      // try the fallback zone
    }
  }
  return now.getHours();
}

/** "Good morning" before noon, "Good afternoon" before 5 pm, else "Good evening" (the hour in the settings time zone). */
export function greeting(hour: number): string {
  return hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening";
}
