/** Blends two #RRGGBB colours: `amount` 0 gives `a`, 1 gives `b` (Flutter's Color.lerp). */
export function mixHex(a: string, b: string, amount: number): string {
  const t = Math.max(0, Math.min(1, amount));
  const channel = (hex: string, i: number) => parseInt(hex.slice(1 + i * 2, 3 + i * 2), 16);
  const out = [0, 1, 2].map((i) => Math.round(channel(a, i) + (channel(b, i) - channel(a, i)) * t));
  return `#${out.map((v) => v.toString(16).padStart(2, "0")).join("")}`.toUpperCase();
}
