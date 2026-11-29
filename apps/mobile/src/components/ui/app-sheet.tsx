import { layout } from "@trace/ui-tokens";
import { type ReactNode, useCallback, useEffect } from "react";
import { BackHandler, Modal, Pressable, StyleSheet, View, useWindowDimensions } from "react-native";
import { Gesture, GestureDetector, GestureHandlerRootView } from "react-native-gesture-handler";
import Animated, { Easing, runOnJS, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from "react-native-reanimated";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";
import { Text } from "./text";

// The app's bottom sheet, copied from the old app's showAppSheet
// (shared/sheets.dart): card colour, top corners 32, a 36×5 grabber, a
// 48-tall header (Cancel, title, action), black 54% scrim, 94% of the screen
// tall (or sized to its content), opens in 380 ms with the settle curve and
// closes in 260 ms, drag down to dismiss. Max width 560 on wide windows.

const SETTLE = Easing.bezier(0.22, 1, 0.36, 1);
const EASE_IN = Easing.bezier(0.55, 0.055, 0.675, 0.19);

export type SheetAction = { label: string; onPress: () => void; strong?: boolean; danger?: boolean; disabled?: boolean };

type Props = {
  open: boolean;
  /** Asked to close (scrim, back, drag, Cancel). Return false from `canClose` to keep it open (unsaved edits). */
  onClose: () => void;
  canClose?: () => boolean;
  title?: string;
  left?: SheetAction;
  right?: SheetAction;
  /** "tall": 94% of the screen (forms); "content": as tall as its content (pickers). */
  size?: "tall" | "content";
  /** Inside a transparent-modal route (New entry, the account form): no RN Modal of its own. */
  route?: boolean;
  children: ReactNode;
  /** Pinned under the scrolling content (keypad, main button). */
  footer?: ReactNode;
};

export function AppSheet(props: Props) {
  if (props.route) return props.open ? <SheetFrame {...props} /> : null;
  return (
    <Modal visible={props.open} transparent animationType="none" statusBarTranslucent navigationBarTranslucent onRequestClose={() => {
      if (props.canClose?.() ?? true) props.onClose();
    }}>
      <GestureHandlerRootView style={styles.fill}>
        <SheetFrame {...props} />
      </GestureHandlerRootView>
    </Modal>
  );
}

function SheetFrame({ onClose, canClose, title, left, right, size = "tall", route = false, children, footer }: Props) {
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  const { height: screenH, width: screenW } = useWindowDimensions();
  const reduced = useReducedMotion();
  const tall = Math.round(screenH * (screenH < 480 ? 1 : screenW >= 600 ? 0.88 : 0.94));
  const y = useSharedValue(screenH);
  const scrim = useSharedValue(0);

  useEffect(() => {
    const d = reduced ? 0 : 380;
    y.value = withTiming(0, { duration: d, easing: SETTLE });
    scrim.value = withTiming(1, { duration: d, easing: SETTLE });
  }, [reduced, scrim, y]);

  const close = useCallback(() => {
    if (canClose && !canClose()) {
      y.value = withTiming(0, { duration: 260, easing: SETTLE });
      return;
    }
    const d = reduced ? 0 : 260;
    scrim.value = withTiming(0, { duration: d, easing: EASE_IN });
    y.value = withTiming(screenH, { duration: d, easing: EASE_IN }, (done) => {
      if (done) runOnJS(onClose)();
    });
  }, [canClose, onClose, reduced, screenH, scrim, y]);

  // Android back closes the sheet (a route sheet handles back through its route).
  useEffect(() => {
    if (!route) return;
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      close();
      return true;
    });
    return () => sub.remove();
  }, [close, route]);

  const drag = Gesture.Pan()
    .activeOffsetY(8)
    .onUpdate((e) => {
      y.value = Math.max(0, e.translationY);
    })
    .onEnd((e) => {
      if (e.translationY > 120 || e.velocityY > 900) runOnJS(close)();
      else y.value = withTiming(0, { duration: 260, easing: SETTLE });
    });

  const panel = useAnimatedStyle(() => ({ transform: [{ translateY: y.value }] }));
  const shade = useAnimatedStyle(() => ({ opacity: scrim.value }));

  return (
    <View style={styles.fill}>
      <Animated.View style={[StyleSheet.absoluteFill, styles.scrim, shade]}>
        <Pressable accessibilityLabel="Close" style={styles.fill} onPress={close} />
      </Animated.View>
      <Animated.View
        style={[
          styles.panel,
          { backgroundColor: c.card, maxHeight: tall + insets.bottom, paddingBottom: footer ? 0 : insets.bottom },
          size === "tall" && { height: tall + insets.bottom },
          panel,
        ]}
      >
        <GestureDetector gesture={drag}>
          <View>
            <View style={styles.grabberRow}>
              <View style={[styles.grabber, { backgroundColor: c.line }]} />
            </View>
            {title || left || right ? (
              <View style={styles.header}>
                <View style={styles.side}>{left ? <Action {...left} onPress={left.label === "Cancel" ? close : left.onPress} /> : null}</View>
                <Text style={[textStyle("headline"), styles.title, { color: c.ink }]} numberOfLines={1}>
                  {title}
                </Text>
                <View style={[styles.side, styles.end]}>{right ? <Action {...right} /> : null}</View>
              </View>
            ) : null}
          </View>
        </GestureDetector>
        <View style={size === "tall" ? styles.fill : undefined}>{children}</View>
        {footer ? <View style={{ paddingBottom: Math.max(insets.bottom, 12) }}>{footer}</View> : null}
      </Animated.View>
    </View>
  );
}

function Action({ label, onPress, strong, danger, disabled }: SheetAction) {
  const { c } = useTheme();
  return (
    <Pressable accessibilityRole="button" disabled={disabled} onPress={onPress} hitSlop={6} style={[styles.action, disabled && styles.dim]}>
      <Text style={[textStyle("body"), { color: danger ? c.expense : c.ink, fontFamily: strong ? "Inter-Bold" : "Inter-Medium" }]}>{label}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  scrim: { backgroundColor: "rgba(0,0,0,0.54)" },
  panel: { position: "absolute", bottom: 0, alignSelf: "center", width: "100%", maxWidth: layout.sheetMaxWidth, borderTopLeftRadius: 32, borderTopRightRadius: 32, overflow: "hidden" },
  grabberRow: { alignItems: "center", paddingTop: 8, paddingBottom: 4 },
  grabber: { width: 36, height: 5, borderRadius: 3 },
  header: { height: 48, flexDirection: "row", alignItems: "center", paddingHorizontal: 4 },
  side: { flex: 1, flexDirection: "row" },
  end: { justifyContent: "flex-end" },
  title: { flex: 2, textAlign: "center" },
  action: { minHeight: 44, paddingHorizontal: 12, justifyContent: "center" },
  dim: { opacity: 0.4 },
});
