import type { BudgetLevel } from "@trace/shared/budgets";
import { fixed, rowColors } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { StyleSheet, View } from "react-native";
import Svg, { Circle } from "react-native-svg";
import { withAlpha } from "@/utils/with-alpha";

export const LEVEL_COLOR: Record<BudgetLevel, string> = { ok: rowColors.green, near: rowColors.amber, over: rowColors.red, paused: rowColors.graphite };

/** A 188 ring of spent ÷ limit (old budgets hero), coloured by level, words in the middle. */
export function BudgetRing({ share, level, children, size = 188 }: { share: number; level: BudgetLevel; children: ReactNode; size?: number }) {
  const stroke = 14;
  const r = (size - stroke) / 2;
  const length = 2 * Math.PI * r;
  const shown = Math.min(1, Math.max(0, share));
  return (
    <View style={{ width: size, height: size, alignSelf: "center" }}>
      <Svg width={size} height={size} viewBox={`0 0 ${size} ${size}`} style={{ transform: [{ rotate: "-90deg" }] }}>
        <Circle cx={size / 2} cy={size / 2} r={r} stroke={withAlpha(fixed.white, 0.1)} strokeWidth={stroke} fill="none" />
        <Circle cx={size / 2} cy={size / 2} r={r} stroke={LEVEL_COLOR[level]} strokeWidth={stroke} fill="none" strokeLinecap="round" strokeDasharray={`${length}`} strokeDashoffset={length * (1 - shown)} />
      </Svg>
      <View style={[StyleSheet.absoluteFill, styles.center]}>{children}</View>
    </View>
  );
}

const styles = StyleSheet.create({ center: { alignItems: "center", justifyContent: "center" } });
