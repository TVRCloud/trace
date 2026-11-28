import { space } from "@trace/ui-tokens";
import type { ErrorBoundaryProps } from "expo-router";
import { router } from "expo-router";
import { TriangleAlert } from "lucide-react-native";
import { useEffect, useRef } from "react";
import { StyleSheet, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { useTheme } from "@/hooks/use-theme";
import { reporter } from "@/lib/telemetry/reporter";
import { Button } from "./button";
import { Text } from "./text";

/**
 * A screen that crashed (expo-router error boundary). Reports the error once,
 * says what happened in plain words, offers a retry and a way home, and shows
 * a short reference so support can find the report.
 */
export function ScreenError({ error, retry }: ErrorBoundaryProps) {
  const { c } = useTheme();
  const reference = useRef(Math.random().toString(16).slice(2, 10));
  useEffect(() => {
    reporter.captureError(error, { tags: { reference: reference.current, boundary: "screen" } });
  }, [error]);

  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: c.bg }]}>
      <View style={styles.body} accessibilityRole="alert">
        <View style={[styles.icon, { backgroundColor: c.card2 }]}>
          <TriangleAlert size={26} color={c.link} />
        </View>
        <Text variant="title2" style={styles.center}>
          This screen didn't load
        </Text>
        <Text variant="bodySm" tone="ink2" style={styles.center}>
          Something went wrong on our side, not yours. Your data is safe. Try again, and if it keeps happening, tell us reference {reference.current}.
        </Text>
      </View>
      <View style={styles.actions}>
        <Button label="Try again" onPress={() => void retry()} />
        <Button label="Go home" variant="secondary" onPress={() => router.replace("/")} />
      </View>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  body: { flex: 1, alignItems: "center", justifyContent: "center", gap: space.s, paddingHorizontal: space.l },
  icon: { width: 60, height: 60, borderRadius: 30, alignItems: "center", justifyContent: "center", marginBottom: space.s },
  center: { textAlign: "center" },
  actions: { gap: space.s, padding: space.gutter },
});
