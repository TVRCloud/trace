import { space } from "@trace/ui-tokens";
import { type ComponentRef, useRef, useState } from "react";
import { StyleSheet, View, useWindowDimensions } from "react-native";
import Animated, { useAnimatedScrollHandler, useReducedMotion, useSharedValue } from "react-native-reanimated";
import { SafeAreaView } from "react-native-safe-area-context";
import { BrandMark } from "@/components/brand/brand-mark";
import { Button } from "@/components/ui/button";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { tour } from "../tour";
import { Lamplight } from "./lamplight";
import { OnboardingPage } from "./onboarding-page";
import { PageDots } from "./page-dots";

/**
 * First-run welcome tour (original onboarding_screen.dart): three pages, then
 * on to sign-up (the original went to Connect). Skippable at any point and
 * swipeable; Continue becomes Get started on the last page.
 */
export function OnboardingScreen({ onFinish }: { onFinish: () => void }) {
  const { c } = useTheme();
  const { width } = useWindowDimensions();
  const reduced = useReducedMotion();
  const pager = useRef<ComponentRef<typeof Animated.ScrollView>>(null);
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
    else pager.current?.scrollTo({ x: (current + 1) * width, animated: !reduced });
  }

  return (
    <View style={[styles.fill, { backgroundColor: c.bg }]}>
      <Lamplight x={x} />
      <SafeAreaView style={styles.fill} edges={["top", "bottom"]}>
        <View style={styles.header}>
          <BrandMark size={30} />
          <View style={styles.fill} />
          <View style={{ opacity: last ? 0 : 1, pointerEvents: last ? "none" : "auto" }}>
            <Button variant="text" label="Skip" onPress={finish} accessibilityElementsHidden={last} />
          </View>
        </View>

        <Animated.ScrollView
          ref={pager}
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
            <OnboardingPage key={page.title} index={i} x={x} width={width} title={page.title} body={page.body}>
              <page.Visual />
            </OnboardingPage>
          ))}
        </Animated.ScrollView>

        <PageDots count={tour.length} x={x} width={width} />
        <View style={styles.footer}>
          <Button label={last ? "Get started" : "Continue"} onPress={next} />
        </View>
      </SafeAreaView>
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  header: { height: 56, flexDirection: "row", alignItems: "center", paddingLeft: space.gutter + 4, paddingRight: space.s },
  footer: { paddingHorizontal: space.gutter + 8, paddingVertical: space.l },
});
