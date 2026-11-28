import { layout, shell, space } from "@trace/ui-tokens";
import type { ReactNode } from "react";
import { RefreshControl, StyleSheet, View } from "react-native";
import Animated, { interpolate, useAnimatedStyle, useSharedValue } from "react-native-reanimated";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { AlertsBell, BackButton, ProfileButton } from "@/components/navigation/bar-buttons";
import { useBarScrollHandler, useBarShown } from "@/components/navigation/bar-visibility";
import { Backdrop, BlurScope } from "@/components/navigation/blur-target";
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
  onRefresh,
  refreshing = false,
  onNearEnd,
  children,
}: {
  title: string;
  back?: boolean;
  showProfile?: boolean;
  showAlerts?: boolean;
  actions?: ReactNode;
  /** Pull to refresh, when the page shows server data. */
  onRefresh?: () => void;
  refreshing?: boolean;
  /** Called when the end of the content is within ~600 points (load the next page). */
  onNearEnd?: () => void;
  children: ReactNode;
}) {
  const { c } = useTheme();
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
      {/* The title bar's blur shows the page scrolling under it. */}
      <BlurScope
        overlay={
          <TitleBar
            title={title}
            height={barExtent}
            top={insets.top}
            left={railRoom}
            progress={progress}
            back={back}
            actions={actions}
            showAlerts={showAlerts}
            showProfile={showProfile}
          />
        }
      >
        <Animated.ScrollView
          onScroll={onScroll}
          scrollEventThrottle={16}
          onMomentumScrollEnd={onNearEnd ? (e) => nearEnd(e.nativeEvent) && onNearEnd() : undefined}
          onScrollEndDrag={onNearEnd ? (e) => nearEnd(e.nativeEvent) && onNearEnd() : undefined}
          refreshControl={
            onRefresh ? (
              <RefreshControl refreshing={refreshing} onRefresh={onRefresh} progressViewOffset={barExtent} tintColor={c.ink2} colors={[c.ink]} progressBackgroundColor={c.card} />
            ) : undefined
          }
          contentContainerStyle={{ paddingTop: barExtent, paddingBottom: bottomRoom + insets.bottom, paddingLeft: railRoom }}
        >
          <View style={[styles.column, maxWidth ? { maxWidth } : null]}>
            <Text accessibilityRole="header" style={[textStyle("largeTitle"), { color: c.ink, marginBottom: space.s }]}>
              {title}
            </Text>
            {children}
          </View>
        </Animated.ScrollView>
      </BlurScope>
    </View>
  );
}

/** True when the bottom of the content is within 600 points of the visible area. */
function nearEnd(e: { contentOffset: { y: number }; contentSize: { height: number }; layoutMeasurement: { height: number } }): boolean {
  return e.contentSize.height - (e.contentOffset.y + e.layoutMeasurement.height) < 600;
}

/** The compact bar: blurred backdrop and hairline fade in with `progress`; back, title, actions, bell, avatar. */
function TitleBar({
  title,
  height,
  top,
  left,
  progress,
  back,
  actions,
  showAlerts,
  showProfile,
}: {
  title: string;
  height: number;
  top: number;
  left: number;
  progress: ReturnType<typeof useAnimatedStyle>;
  back: boolean;
  actions?: ReactNode;
  showAlerts: boolean;
  showProfile: boolean;
}) {
  const { c, dark } = useTheme();
  return (
    <View style={[styles.bar, { height, paddingTop: top, paddingLeft: left, pointerEvents: "box-none" }]}>
      <Animated.View style={[StyleSheet.absoluteFill, { pointerEvents: "none" }, progress]}>
        <Backdrop intensity={60} dark={dark} />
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
