import { BlurTargetView, BlurView } from "expo-blur";
import { type ComponentRef, createContext, type ReactNode, type RefObject, useContext, useRef } from "react";
import { Platform, StyleSheet, type View, type ViewStyle } from "react-native";

// Android blurs only what sits inside a BlurTargetView, given to each BlurView
// as `blurTarget` (expo-blur 58). A screen wraps its content in <BlurSource>,
// and glass drawn over it (<Backdrop>) finds that source through context.

type TargetRef = RefObject<ComponentRef<typeof View> | null>;
const BlurTargetContext = createContext<TargetRef | null>(null);

/** Provides a blur source for the glass inside `overlay`; `children` is what gets blurred. */
export function BlurScope({ children, overlay, style }: { children: ReactNode; overlay: ReactNode; style?: ViewStyle }) {
  const ref = useRef<ComponentRef<typeof View>>(null);
  return (
    <BlurTargetContext.Provider value={ref}>
      <BlurTargetView ref={ref} style={style ?? styles.fill}>
        {children}
      </BlurTargetView>
      {overlay}
    </BlurTargetContext.Provider>
  );
}

/** A blurred backdrop filling its parent, blurring the nearest BlurScope's content. */
export function Backdrop({ intensity, dark, style }: { intensity: number; dark: boolean; style?: ViewStyle }) {
  const target = useContext(BlurTargetContext);
  return (
    <BlurView
      intensity={intensity}
      tint={dark ? "dark" : "light"}
      blurTarget={target ?? undefined}
      // Real blur on Android 12+ when there's a source; otherwise the translucent tint on top carries the look.
      blurMethod={Platform.OS === "android" && target ? "dimezisBlurViewSdk31Plus" : "none"}
      style={[StyleSheet.absoluteFill, style]}
    />
  );
}

const styles = StyleSheet.create({ fill: { flex: 1 } });
