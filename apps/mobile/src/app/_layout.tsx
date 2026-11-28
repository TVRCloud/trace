import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { Stack } from "expo-router";
import * as SplashScreen from "expo-splash-screen";
import { StatusBar } from "expo-status-bar";
import { useCallback, useEffect, useMemo, useState } from "react";
import { View } from "react-native";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { OnboardingContext } from "@/features/onboarding/onboarding-context";
import { loadOnboardingDone, saveOnboardingDone } from "@/features/onboarding/onboarding-store";
import { SplashOverlay } from "@/features/splash/splash-overlay";
import { authClient } from "@/lib/auth-client";
import { useTheme } from "@/theme";

// Keep the native launch screen up until we know where to start.
void SplashScreen.preventAutoHideAsync();

const queryClient = new QueryClient();

// Flow (original lib/router.dart, with sign-in in place of Connect):
// first run → the welcome tour, once → sign-up / sign-in → the app.
// A signed-in phone counts as having seen the tour.
export default function RootLayout() {
  const { c, dark } = useTheme();
  const { data: session, isPending } = authClient.useSession();
  const [tourDone, setTourDone] = useState(loadOnboardingDone);
  const [splash, setSplash] = useState(true);

  useEffect(() => {
    // The animated overlay opens on exactly what the native screen shows, so hiding it here has no jump.
    if (!isPending) SplashScreen.hide();
  }, [isPending]);

  const finish = useCallback(() => {
    saveOnboardingDone();
    setTourDone(true);
  }, []);
  const onboarding = useMemo(() => ({ finish }), [finish]);
  const hideSplash = useCallback(() => setSplash(false), []);

  if (isPending) return null;

  const signedIn = !!session;
  const seenTour = tourDone || signedIn;

  return (
    <SafeAreaProvider>
      <QueryClientProvider client={queryClient}>
        <OnboardingContext.Provider value={onboarding}>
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
        </OnboardingContext.Provider>
      </QueryClientProvider>
    </SafeAreaProvider>
  );
}
