/** Hex colour with an alpha (0–1), for glows: "#E58A4B" + 0.22 → "#E58A4B38". */
export function withAlpha(hex: string, alpha: number): string {
  const a = Math.round(Math.max(0, Math.min(1, alpha)) * 255)
    .toString(16)
    .padStart(2, "0");
  return `${hex.slice(0, 7)}${a}`;
}
