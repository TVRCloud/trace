import { radii, space } from "@trace/ui-tokens";
import { ChevronLeft } from "lucide-react-native";
import { Pressable, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, withTiming } from "react-native-reanimated";
import { BrandMark } from "@/components/brand/brand-mark";
import { useTheme } from "@/hooks/use-theme";

function Segment({ done }: { done: boolean }) {
  const { c } = useTheme();
  const fill = useAnimatedStyle(() => ({ transform: [{ scaleX: withTiming(done ? 1 : 0, { duration: 260 }) }] }));
  return (
    <View style={[styles.segment, { backgroundColor: c.card2 }]}>
      <Animated.View style={[styles.fill, { backgroundColor: c.hero }, fill]} />
    </View>
  );
}

/**
 * The auth screens' top bar: a back button when there's a step to go back to
 * (otherwise the brand mark), and the step progress on the sign-up flow.
 */
export function AuthTopBar({ onBack, step, total }: { onBack?: () => void; step?: number; total?: number }) {
  const { c } = useTheme();
  return (
    <View style={styles.bar}>
      {onBack ? (
        <Pressable accessibilityRole="button" accessibilityLabel="Back" onPress={onBack} hitSlop={8} style={styles.back}>
          <ChevronLeft size={28} color={c.ink} strokeWidth={2.2} />
        </Pressable>
      ) : (
        <BrandMark size={40} />
      )}
      {total ? (
        <View
          style={styles.progress}
          accessible
          accessibilityRole="progressbar"
          accessibilityLabel={`Step ${(step ?? 0) + 1} of ${total}`}
        >
          {Array.from({ length: total }, (_, i) => (
            <Segment key={i} done={i <= (step ?? 0)} />
          ))}
        </View>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  bar: { flexDirection: "row", alignItems: "center", gap: space.l, minHeight: 44, marginTop: space.s },
  back: { width: 40, height: 44, justifyContent: "center", marginLeft: -6 },
  progress: { flex: 1, flexDirection: "row", gap: 6 },
  segment: { flex: 1, height: 3, borderRadius: radii.pill, overflow: "hidden" },
  fill: { height: "100%", borderRadius: radii.pill, transformOrigin: "left" },
});
