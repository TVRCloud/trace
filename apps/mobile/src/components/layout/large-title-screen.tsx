import { layout, shell, space } from "@trace/ui-tokens";
import { BlurView } from "expo-blur";
import type { ReactNode } from "react";
import { Platform, StyleSheet, View } from "react-native";
import Animated, { interpolate, useAnimatedStyle, useSharedValue } from "react-native-reanimated";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { AlertsBell, BackButton, ProfileButton } from "@/components/navigation/bar-buttons";
import { useBarScrollHandler, useBarShown } from "@/components/navigation/bar-visibility";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { useWindowClass } from "@/hooks/use-window-class";
import { textStyle } from "@/theme/typography";

/**
 * A page with a large left-aligned title that scrolls away with the content
 * while a compact centred title fades into a blurred bar with a hairline
 * (original LargeTitleScaffold and DetailScaffold). Tab roots show the
 * profile avatar; pushed pages show a round back button. The Alerts bell is
 * the right-most button unless turned off. The column is capped on wide
 * windows and clears the tab bar or the side rail.
 */
export function LargeTitleScreen({
  title,
  back = false,
  showProfile = false,
  showAlerts = true,
  actions,
  children,
}: {
  title: string;
  back?: boolean;
  showProfile?: boolean;
  showAlerts?: boolean;
  actions?: ReactNode;
  children: ReactNode;
}) {
  const { c, dark } = useTheme();
  const insets = useSafeAreaInsets();
  const { windowClass, hasRail } = useWindowClass();
  const inTabs = useBarShown() !== null;
  const scrollY = useSharedValue(0);
  const onScroll = useBarScrollHandler(scrollY);

  const barExtent = insets.top + shell.titleBarHeight;
  const railRoom = inTabs && hasRail ? shell.railWidth + shell.railInset * 2 : 0;
  const maxWidth = windowClass === "expanded" ? layout.contentExpanded : windowClass === "medium" ? layout.contentMedium : undefined;
  const bottomRoom = inTabs && !hasRail ? shell.barClearance : space.xl;

  const progress = useAnimatedStyle(() => ({ opacity: interpolate(scrollY.value, [0, shell.titleHandover], [0, 1], "clamp") }));

  return (
    <View style={[styles.fill, { backgroundColor: c.bg }]}>
      <Animated.ScrollView
        onScroll={onScroll}
        scrollEventThrottle={16}
        contentContainerStyle={{ paddingTop: barExtent, paddingBottom: bottomRoom + insets.bottom, paddingLeft: railRoom }}
      >
        <View style={[styles.column, maxWidth ? { maxWidth } : null]}>
          <Text accessibilityRole="header" style={[textStyle("largeTitle"), { color: c.ink, marginBottom: space.s }]}>
            {title}
          </Text>
          {children}
        </View>
      </Animated.ScrollView>

      <View style={[styles.bar, { height: barExtent, paddingTop: insets.top, paddingLeft: railRoom, pointerEvents: "box-none" }]}>
        <Animated.View style={[StyleSheet.absoluteFill, { pointerEvents: "none" }, progress]}>
          <BlurView
            intensity={60}
            tint={dark ? "dark" : "light"}
            experimentalBlurMethod={Platform.OS === "android" ? "dimezisBlurView" : undefined}
            style={StyleSheet.absoluteFill}
          />
          <View style={[StyleSheet.absoluteFill, { backgroundColor: c.bg, opacity: 0.72 }]} />
          <View style={[styles.hairline, { backgroundColor: c.line }]} />
        </Animated.View>
        <View style={[styles.barRow, { pointerEvents: "box-none" }]}>
          <View style={styles.side}>{back ? <BackButton /> : null}</View>
          <Animated.View style={[styles.compactTitle, { pointerEvents: "none" }, progress]}>
            <Text numberOfLines={1} style={[textStyle("headline"), { color: c.ink }]}>
              {title}
            </Text>
          </Animated.View>
          <View style={[styles.side, styles.actions]}>
            {actions}
            {showAlerts ? <AlertsBell /> : null}
            {showProfile ? <ProfileButton /> : null}
          </View>
        </View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  column: { width: "100%", alignSelf: "center", paddingHorizontal: space.gutter },
  bar: { position: "absolute", top: 0, left: 0, right: 0 },
  hairline: { position: "absolute", left: 0, right: 0, bottom: 0, height: StyleSheet.hairlineWidth },
  barRow: { flex: 1, flexDirection: "row", alignItems: "center", paddingHorizontal: space.gutter },
  side: { flex: 1, flexDirection: "row", alignItems: "center" },
  actions: { justifyContent: "flex-end", gap: space.s },
  compactTitle: { flexShrink: 1, alignItems: "center", paddingHorizontal: space.s },
});
