import { QueryClientProvider } from "@tanstack/react-query";
import { Stack } from "expo-router";
import * as SplashScreen from "expo-splash-screen";
import { StatusBar } from "expo-status-bar";
import { useCallback, useMemo, useState } from "react";
import { View } from "react-native";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { useLaunchState } from "@/features/launch/hooks/use-launch-state";
import { LaunchContext } from "@/features/launch/launch-context";
import { SplashOverlay } from "@/features/splash/components/splash-overlay";
import { useTheme } from "@/hooks/use-theme";
import { queryClient } from "@/lib/query-client";

// Keep the native launch screen up until we know where to start.
void SplashScreen.preventAutoHideAsync();

export default function RootLayout() {
  const { c, dark } = useTheme();
  const { ready, signedIn, seenTour, finishTour } = useLaunchState();
  const [splash, setSplash] = useState(true);
  const launch = useMemo(() => ({ finishTour }), [finishTour]);
  const hideSplash = useCallback(() => setSplash(false), []);

  if (!ready) return null;

  return (
    <SafeAreaProvider>
      <QueryClientProvider client={queryClient}>
        <LaunchContext.Provider value={launch}>
          <View style={{ flex: 1, backgroundColor: c.bg }}>
            <Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: c.bg }, animation: "fade" }}>
              <Stack.Protected guard={!seenTour}>
                <Stack.Screen name="welcome" />
              </Stack.Protected>
              <Stack.Protected guard={seenTour && !signedIn}>
                <Stack.Screen name="sign-up" />
                <Stack.Screen name="sign-in" />
              </Stack.Protected>
              <Stack.Protected guard={signedIn}>
                <Stack.Screen name="index" />
              </Stack.Protected>
            </Stack>
            {splash && <SplashOverlay onDone={hideSplash} />}
          </View>
          <StatusBar style={dark ? "light" : "dark"} />
        </LaunchContext.Provider>
      </QueryClientProvider>
    </SafeAreaProvider>
  );
}
