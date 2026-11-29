import { QueryClientProvider } from "@tanstack/react-query";
import { Stack } from "expo-router";
import * as SplashScreen from "expo-splash-screen";
import { StatusBar } from "expo-status-bar";
import { useCallback, useMemo, useState } from "react";
import { View } from "react-native";
import { GestureHandlerRootView } from "react-native-gesture-handler";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { AppUpdateProvider } from "@/features/app-update/components/app-update-provider";
import { useLaunchState } from "@/features/launch/hooks/use-launch-state";
import { LaunchContext } from "@/features/launch/launch-context";
import { SplashOverlay } from "@/features/splash/components/splash-overlay";
import { Snackbar } from "@/components/ui/snackbar";
import { snackbar, useSnackbar } from "@/lib/snackbar";
import { useAppConfigSource } from "@/hooks/use-app-config";
import { useScreenshotPolicy } from "@/hooks/use-screenshot-policy";
import { useTelemetry } from "@/hooks/use-telemetry";
import { useTheme } from "@/hooks/use-theme";
import { startTelemetry } from "@/lib/telemetry/reporter";
import { AppConfigContext } from "@/lib/app-config";
import { queryClient } from "@/lib/query-client";

// Keep the native launch screen up until we know where to start.
void SplashScreen.preventAutoHideAsync();
// Error tracking from the first moment (ADR 0019); errors before it loads are queued.
startTelemetry();

/** Any screen that throws shows this instead of a blank app, and is reported. */
export { ScreenError as ErrorBoundary } from "@/components/ui/screen-error";

export default function RootLayout() {
  const { c, dark } = useTheme();
  const { ready, signedIn, userId, seenTour, finishTour } = useLaunchState();
  useTelemetry(userId);
  const appConfig = useAppConfigSource();
  useScreenshotPolicy(appConfig.screenshots_allowed);
  const [splash, setSplash] = useState(true);
  const launch = useMemo(() => ({ finishTour }), [finishTour]);
  const hideSplash = useCallback(() => setSplash(false), []);

  if (!ready) return null;

  return (
    <GestureHandlerRootView style={{ flex: 1 }}>
    <SafeAreaProvider>
      <QueryClientProvider client={queryClient}>
        <AppConfigContext.Provider value={appConfig}>
        <AppUpdateProvider>
        <LaunchContext.Provider value={launch}>
          <View style={{ flex: 1, backgroundColor: c.bg }}>
            <Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: c.bg }, animation: "slide_from_right" }}>
              <Stack.Protected guard={!seenTour}>
                <Stack.Screen name="welcome" options={{ animation: "fade" }} />
              </Stack.Protected>
              <Stack.Protected guard={seenTour && !signedIn}>
                <Stack.Screen name="sign-up" options={{ animation: "fade" }} />
                <Stack.Screen name="sign-in" options={{ animation: "fade" }} />
              </Stack.Protected>
              {/* Signed in: the three tabs, with Review, Plan, Profile and Alerts pushed over them; New entry and the account form as sheets. */}
              <Stack.Protected guard={signedIn}>
                <Stack.Screen name="(tabs)" options={{ animation: "fade" }} />
                <Stack.Screen name="review" />
                <Stack.Screen name="plan" />
                <Stack.Screen name="profile" />
                <Stack.Screen name="preferences" />
                <Stack.Screen name="categories" />
                <Stack.Screen name="capture" />
                <Stack.Screen name="alerts" />
                {/* Drawn by AppSheet (the old app's sheet), so the route itself is a see-through layer. */}
                <Stack.Screen name="new-entry" options={{ presentation: "transparentModal", animation: "none", contentStyle: { backgroundColor: "transparent" } }} />
                <Stack.Screen name="account" options={{ presentation: "transparentModal", animation: "none", contentStyle: { backgroundColor: "transparent" } }} />
              </Stack.Protected>
            </Stack>
            <GlobalSnackbar />
            {splash && <SplashOverlay onDone={hideSplash} />}
          </View>
          <StatusBar style={dark ? "light" : "dark"} />
        </LaunchContext.Provider>
        </AppUpdateProvider>
        </AppConfigContext.Provider>
      </QueryClientProvider>
    </SafeAreaProvider>
    </GestureHandlerRootView>
  );
}

/** The app-wide snackbar (Undo after a delete), above every screen. */
function GlobalSnackbar() {
  const message = useSnackbar();
  return <Snackbar message={message} onHide={snackbar.hide} />;
}
