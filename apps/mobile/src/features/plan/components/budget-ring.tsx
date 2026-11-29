import type { BudgetLevel } from "@trace/shared/budgets";
import type { ReactNode } from "react";
import { StyleSheet, View } from "react-native";
import Svg, { Circle } from "react-native-svg";
import { type Theme, useTheme } from "@/hooks/use-theme";
import { withAlpha } from "@/utils/with-alpha";

/** Level colours (old budget_look): ok income, near amber, over expense, paused ink3. */
export function levelColor(level: BudgetLevel, c: Theme["c"]): string {
  return level === "ok" ? c.income : level === "near" ? c.amber : level === "over" ? c.expense : c.ink3;
}

/** The 188 ring (old BudgetRing): stroke 14, track ink 9%, a soft glow under the arc, words in the middle. */
export function BudgetRing({ share, level, children, size = 188 }: { share: number; level: BudgetLevel; children: ReactNode; size?: number }) {
  const { c } = useTheme();
  const stroke = 14;
  const r = (size - stroke) / 2;
  const length = 2 * Math.PI * r;
  const shown = Math.min(1, Math.max(0, share));
  const color = levelColor(level, c);
  const arc = { cx: size / 2, cy: size / 2, r, fill: "none", strokeLinecap: "round" as const, strokeDasharray: `${length}`, strokeDashoffset: length * (1 - shown) };
  return (
    <View style={{ width: size, height: size, alignSelf: "center" }}>
      <Svg width={size} height={size} viewBox={`0 0 ${size} ${size}`} style={{ transform: [{ rotate: "-90deg" }] }}>
        <Circle cx={size / 2} cy={size / 2} r={r} stroke={withAlpha(c.ink.slice(0, 7), 0.09)} strokeWidth={stroke} fill="none" />
        {shown > 0 ? <Circle {...arc} stroke={withAlpha(color.slice(0, 7), 0.38)} strokeWidth={stroke * 1.55} /> : null}
        {shown > 0 ? <Circle {...arc} stroke={color} strokeWidth={stroke} /> : null}
      </Svg>
      <View style={[StyleSheet.absoluteFill, styles.center]}>{children}</View>
    </View>
  );
}

const styles = StyleSheet.create({ center: { alignItems: "center", justifyContent: "center", padding: 24 } });
