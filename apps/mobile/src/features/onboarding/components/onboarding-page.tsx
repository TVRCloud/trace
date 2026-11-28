import { layout, space } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { ScrollView, StyleSheet, View } from "react-native";
import Animated, { Extrapolation, type SharedValue, interpolate, useAnimatedStyle } from "react-native-reanimated";
import { Text } from "@/components/ui/text";
import { textStyle } from "@/theme/typography";

/** The width the visuals are drawn at (a phone's page less its margins). */
const VISUAL_WIDTH = 312;

/**
 * One tour page. The visual and the words drift at different speeds as you
 * swipe, so the pages feel layered rather than flat. Scrolls instead of
 * clipping when large text needs more room.
 */
export function OnboardingPage({
  index,
  x,
  width,
  title,
  body,
  children,
}: {
  index: number;
  x: SharedValue<number>;
  width: number;
  title: string;
  body: string;
  children: ReactNode;
}) {
  // delta: -1..1, how far this page is from the centre; active: 1 when centred.
  const visual = useAnimatedStyle(() => {
    const delta = interpolate(x.value / width - index, [-1, 1], [-1, 1], Extrapolation.CLAMP);
    const active = 1 - Math.abs(delta);
    return { opacity: active, transform: [{ translateX: -delta * 90 }, { scale: 0.92 + 0.08 * active }] };
  });
  const words = useAnimatedStyle(() => {
    const delta = interpolate(x.value / width - index, [-1, 1], [-1, 1], Extrapolation.CLAMP);
    const active = 1 - Math.abs(delta);
    return { opacity: 1 - (1 - active) * (1 - active), transform: [{ translateX: -delta * 28 }] };
  });

  return (
    <View style={{ width }}>
      <ScrollView contentContainerStyle={styles.content} showsVerticalScrollIndicator={false}>
        <Animated.View style={[styles.visual, visual]}>
          <View style={{ width: Math.min(VISUAL_WIDTH, width - (space.gutter + 8) * 2) }}>{children}</View>
        </Animated.View>
        <Animated.View style={[styles.words, words]}>
          <Text accessibilityRole="header" style={textStyle("largeTitle", { size: 32, leading: 1.1, tracking: -0.8 })}>
            {title}
          </Text>
          <Text variant="body" tone="ink2" style={{ marginTop: space.m }}>
            {body}
          </Text>
        </Animated.View>
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  content: {
    flexGrow: 1,
    paddingHorizontal: space.gutter + 8,
    paddingBottom: space.l,
    maxWidth: layout.contentMedium,
    alignSelf: "center",
    width: "100%",
  },
  visual: { flex: 1, alignItems: "center", justifyContent: "center", minHeight: 300 },
  words: { width: "100%" },
});
