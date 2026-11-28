import { fixed, hero, radii, space } from "@trace/ui-tokens";
import { KeyRound, Landmark, Lock, type LucideIcon, ShieldCheck } from "lucide-react-native";
import { StyleSheet, View } from "react-native";
import Animated, { type SharedValue, useAnimatedProps } from "react-native-reanimated";
import Svg, { Circle } from "react-native-svg";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { useLoop } from "../hooks/use-loop";

const AnimatedCircle = Animated.createAnimatedComponent(Circle);
const SIZE = 220;

function Ring({ t, index, color }: { t: SharedValue<number>; index: number; color: string }) {
  const props = useAnimatedProps(() => {
    const p = (t.value + index / 3) % 1;
    return { r: 52 + p * 58, strokeOpacity: (1 - p) * 0.35 };
  });
  return <AnimatedCircle cx={SIZE / 2} cy={SIZE / 2} fill="none" stroke={color} strokeWidth={1.5} animatedProps={props} />;
}

function Chip({ icon: Icon, label }: { icon: LucideIcon; label: string }) {
  const { c } = useTheme();
  return (
    <View style={[styles.chip, { backgroundColor: c.card }]}>
      <Icon size={18} color={c.income} />
      <Text style={[textStyle("caption", { size: 14 }), styles.chipLabel, { color: c.ink }]}>{label}</Text>
    </View>
  );
}

/** Tour page 2: a lock at the centre of slowly pulsing rings, with the three guarantees as chips. */
export function PrivacyVisual() {
  const { c } = useTheme();
  const t = useLoop(3200);
  return (
    <View style={styles.center}>
      <View style={styles.stage}>
        <Svg width={SIZE} height={SIZE} style={StyleSheet.absoluteFill}>
          {[0, 1, 2].map((i) => (
            <Ring key={i} t={t} index={i} color={c.hero} />
          ))}
        </Svg>
        <Squircle radius={30} fill={hero.gradient[0]} style={styles.lockTile}>
          <Lock size={46} color={fixed.glowEmber} strokeWidth={2.2} />
        </Squircle>
      </View>
      <View style={styles.chips}>
        <Chip icon={KeyRound} label="OTPs never kept" />
        <Chip icon={ShieldCheck} label="Encrypted on-device" />
        <Chip icon={Landmark} label="Bank senders only" />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  center: { alignItems: "center" },
  stage: { width: SIZE, height: SIZE, alignItems: "center", justifyContent: "center", marginBottom: space.s },
  lockTile: {
    width: 96,
    height: 96,
    alignItems: "center",
    justifyContent: "center",
    shadowColor: fixed.glowEmber,
    shadowOpacity: 0.28,
    shadowRadius: 28,
    shadowOffset: { width: 0, height: 12 },
    elevation: 12,
  },
  chips: { flexDirection: "row", flexWrap: "wrap", justifyContent: "center", gap: 8 },
  chip: { flexDirection: "row", alignItems: "center", gap: 8, paddingLeft: 12, paddingRight: 16, paddingVertical: 9, borderRadius: radii.pill },
  chipLabel: { fontFamily: "Inter-SemiBold" },
});
