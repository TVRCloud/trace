/** How far `current` is from `previous`, in percent; null when there is nothing to compare with. */
export function percentChange(current: number, previous: number): number | null {
  return previous > 0 ? ((current - previous) / previous) * 100 : null;
}

/** "3%", "12.4%", "<1%": a percent for a chip (the sign and arrow are drawn beside it). One decimal under 10%. */
export function percentText(percent: number): string {
  const abs = Math.abs(percent);
  if (abs > 0 && abs < 1) return "<1%";
  return abs < 10 ? `${+abs.toFixed(1)}%` : `${Math.round(abs)}%`;
}
