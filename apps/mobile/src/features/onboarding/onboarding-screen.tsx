import { fixed, layout, radii, space } from "@trace/ui-tokens";
import { type ComponentRef, useRef, useState } from "react";
import { ScrollView, StyleSheet, View, useWindowDimensions } from "react-native";
import Animated, {
  Extrapolation,
  type SharedValue,
  interpolate,
  interpolateColor,
  useAnimatedScrollHandler,
  useAnimatedStyle,
  useReducedMotion,
  useSharedValue,
} from "react-native-reanimated";
import { SafeAreaView } from "react-native-safe-area-context";
import Svg, { Defs, RadialGradient, Rect, Stop } from "react-native-svg";
import { BrandMark } from "@/components/brand-mark";
import { Button } from "@/components/button";
import { Haptics } from "@/components/haptics";
import { Text } from "@/components/text";
import { textStyle, useTheme, withAlpha } from "@/theme";
import { CaptureVisual, InsightVisual, PrivacyVisual } from "./visuals";

// First-run welcome tour (original onboarding_screen.dart): three pages, one
// idea each (what it does, why it's safe, what you get), then on to sign-up
// (the original went to Connect). Graphite look: warm lamplight on the page
// that drifts with the swipe, left-set Bricolage titles, the captured payment
// written onto a hero card. Skippable at any point, swipeable, and the visuals
// drift at a different speed from the text so the pages feel layered.

/** The width the visuals are drawn at (a phone's page less its margins). */
const VISUAL_WIDTH = 312;

const tour = [
  {
    title: "Every bank alert,\nturned into a record",
    body: "Payment texts and bank-app notifications are read on this phone and added to your ledger. No typing.",
    Visual: CaptureVisual,
  },
  {
    title: "Private by design",
    body: "Only real bank messages are kept. One-time passwords are dropped, and everything is encrypted on your phone.",
    Visual: PrivacyVisual,
  },
  {
    title: "See where it goes",
    body: "Balances, monthly spending and categories at a glance. Anything uncertain waits for one tap to confirm.",
    Visual: InsightVisual,
  },
];

export function OnboardingScreen({ onFinish }: { onFinish: () => void }) {
  const { c, dark } = useTheme();
  const { width, height } = useWindowDimensions();
  const reduced = useReducedMotion();
  const scroller = useRef<ComponentRef<typeof Animated.ScrollView>>(null);
  const x = useSharedValue(0);
  const [current, setCurrent] = useState(0);
  const last = current === tour.length - 1;

  const onScroll = useAnimatedScrollHandler((e) => {
    x.value = e.contentOffset.x;
  });

  function finish() {
    Haptics.success();
    onFinish();
  }

  function next() {
    Haptics.select();
    if (last) finish();
    else scroller.current?.scrollTo({ x: (current + 1) * width, animated: !reduced });
  }

  // Lamplight: a warm ember pool from the top that drifts left with the swipe, cool slate from below.
  const lamp = useAnimatedStyle(() => ({ transform: [{ translateX: -(x.value / width) * width * 0.25 }] }));

  return (
    <View style={[styles.fill, { backgroundColor: c.bg }]}>
      <Animated.View style={[StyleSheet.absoluteFill, { width: width * 1.6 }, lamp]} pointerEvents="none">
        <Svg width={width * 1.6} height={height}>
          <Defs>
            <RadialGradient id="ember" cx={width * 0.85} cy={-height * 0.05} r={width * 1.1} gradientUnits="userSpaceOnUse">
              <Stop offset="0" stopColor={c.hero} stopOpacity={dark ? 0.22 : 0.18} />
              <Stop offset="1" stopColor={c.hero} stopOpacity={0} />
            </RadialGradient>
          </Defs>
          <Rect width={width * 1.6} height={height} fill="url(#ember)" />
        </Svg>
      </Animated.View>
      <Svg style={StyleSheet.absoluteFill} width={width} height={height} pointerEvents="none">
        <Defs>
          <RadialGradient id="slate" cx={0} cy={height * 1.05} r={width} gradientUnits="userSpaceOnUse">
            <Stop offset="0" stopColor={fixed.glowSlate} stopOpacity={dark ? 0.28 : 0.1} />
            <Stop offset="1" stopColor={fixed.glowSlate} stopOpacity={0} />
          </RadialGradient>
        </Defs>
        <Rect width={width} height={height} fill="url(#slate)" />
      </Svg>

      <SafeAreaView style={styles.fill} edges={["top", "bottom"]}>
        <View style={styles.header}>
          <BrandMark size={30} />
          <View style={{ flex: 1 }} />
          <View style={{ opacity: last ? 0 : 1 }} pointerEvents={last ? "none" : "auto"}>
            <Button variant="text" label="Skip" onPress={finish} accessibilityElementsHidden={last} />
          </View>
        </View>

        <Animated.ScrollView
          ref={scroller}
          horizontal
          pagingEnabled
          showsHorizontalScrollIndicator={false}
          onScroll={onScroll}
          scrollEventThrottle={16}
          onMomentumScrollEnd={(e) => {
            const page = Math.round(e.nativeEvent.contentOffset.x / width);
            if (page !== current) Haptics.select();
            setCurrent(page);
          }}
          style={styles.fill}
        >
          {tour.map((page, i) => (
            <Page key={page.title} index={i} x={x} width={width} title={page.title} body={page.body}>
              <page.Visual />
            </Page>
          ))}
        </Animated.ScrollView>

        <Dots count={tour.length} x={x} width={width} />
        <View style={styles.footer}>
          <Button label={last ? "Get started" : "Continue"} onPress={next} />
        </View>
      </SafeAreaView>
    </View>
  );
}

function Page({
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
  children: React.ReactNode;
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
      <ScrollView contentContainerStyle={styles.pageContent} showsVerticalScrollIndicator={false}>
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

function Dot({ i, x, width }: { i: number; x: SharedValue<number>; width: number }) {
  const { c } = useTheme();
  const style = useAnimatedStyle(() => {
    const on = 1 - Math.min(1, Math.abs(x.value / width - i));
    return {
      width: 8 + 18 * on,
      backgroundColor: interpolateColor(on, [0, 1], [withAlpha(c.ink3, 0.4), c.primary]),
    };
  });
  return <Animated.View style={[styles.dot, style]} />;
}

function Dots({ count, x, width }: { count: number; x: SharedValue<number>; width: number }) {
  return (
    <View style={styles.dots} accessibilityRole="progressbar" accessibilityLabel={`${count} pages`}>
      {Array.from({ length: count }, (_, i) => (
        <Dot key={i} i={i} x={x} width={width} />
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  header: { height: 56, flexDirection: "row", alignItems: "center", paddingLeft: space.gutter + 4, paddingRight: space.s },
  pageContent: {
    flexGrow: 1,
    paddingHorizontal: space.gutter + 8,
    paddingBottom: space.l,
    maxWidth: layout.contentMedium,
    alignSelf: "center",
    width: "100%",
  },
  visual: { flex: 1, alignItems: "center", justifyContent: "center", minHeight: 300 },
  words: { width: "100%" },
  dots: { flexDirection: "row", justifyContent: "center", gap: 6 },
  dot: { height: 8, borderRadius: radii.sm / 3 },
  footer: { paddingHorizontal: space.gutter + 8, paddingVertical: space.l },
});
