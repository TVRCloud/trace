/** "Good morning" before noon, "Good afternoon" before 5 pm, else "Good evening" (the device's hour: it is a greeting, not a figure). */
export function greeting(hour: number): string {
  return hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening";
}
