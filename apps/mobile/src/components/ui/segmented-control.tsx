import { fixed, radii } from "@trace/ui-tokens";
import { useEffect, useState } from "react";
import { type LayoutChangeEvent, Pressable, StyleSheet, View } from "react-native";
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withSpring } from "react-native-reanimated";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { Text } from "./text";

/** Two-to-four way switch with a thumb that slides to the chosen option (original SegmentedPills). */
export function SegmentedControl<T extends string>({
  options,
  value,
  onChange,
}: {
  options: readonly { value: T; label: string }[];
  value: T;
  onChange: (value: T) => void;
}) {
  const { c, dark } = useTheme();
  const reduced = useReducedMotion();
  const [width, setWidth] = useState(0);
  const index = Math.max(0, options.findIndex((o) => o.value === value));
  const segment = width / options.length;
  const x = useSharedValue(index * segment);
  useEffect(() => {
    x.value = reduced ? index * segment : withSpring(index * segment, { mass: 1, stiffness: 420, damping: 41 });
  }, [index, segment, reduced, x]);
  const thumb = useAnimatedStyle(() => ({ transform: [{ translateX: x.value }] }));

  return (
    <View
      accessibilityRole="tablist"
      style={[styles.track, { backgroundColor: dark ? c.card : c.card2 }]}
      onLayout={(e: LayoutChangeEvent) => setWidth(e.nativeEvent.layout.width - 6)}
    >
      {width > 0 && (
        <Animated.View
          style={[
            styles.thumb,
            { width: segment, backgroundColor: dark ? fixed.segmentThumbDark : c.card },
            !dark && styles.thumbShadow,
            thumb,
          ]}
        />
      )}
      {options.map((o) => {
        const selected = o.value === value;
        return (
          <Pressable
            key={o.value}
            style={styles.option}
            accessibilityRole="tab"
            accessibilityState={{ selected }}
            onPress={() => {
              if (!selected) Haptics.select();
              onChange(o.value);
            }}
          >
            <Text variant="caption" tone={selected ? "ink" : "ink2"} style={styles.label} numberOfLines={1}>
              {o.label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  // Old SegmentedPills: track padding 3, segments 40 tall, 13/700 labels.
  track: { flexDirection: "row", padding: 3, borderRadius: radii.pill },
  thumb: { position: "absolute", top: 3, bottom: 3, left: 3, borderRadius: radii.pill },
  thumbShadow: { shadowColor: "#000000", shadowOpacity: 0.06, shadowRadius: 12, shadowOffset: { width: 0, height: 2 }, elevation: 1 },
  option: { flex: 1, alignItems: "center", justifyContent: "center", minHeight: 40, paddingHorizontal: 10, paddingVertical: 8 },
  label: { fontFamily: "Inter-Bold" },
});
