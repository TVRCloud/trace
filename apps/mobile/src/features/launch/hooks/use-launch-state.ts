import { useFonts } from "expo-font";
import * as SplashScreen from "expo-splash-screen";
import { useCallback, useEffect, useState } from "react";
import { authClient } from "@/lib/auth-client";
import { FONT_FILES } from "@/theme/fonts";
import { loadTourDone, saveTourDone } from "../utils/tour-storage";

/**
 * Where the app starts (original lib/router.dart, with sign-in in place of
 * Connect): first run → the welcome tour, once → sign-up / sign-in → the app.
 * A signed-in phone counts as having seen the tour. Hides the native splash
 * once the session is known.
 */
export function useLaunchState() {
  const { data: session, isPending } = authClient.useSession();
  // Fonts are embedded in builds (expo-font plugin); Expo Go can't embed, so
  // they're also loaded here. In a build this resolves at once.
  const [fontsLoaded, fontError] = useFonts(FONT_FILES);
  const fontsReady = fontsLoaded || !!fontError;
  const [tourDone, setTourDone] = useState(loadTourDone);
  // Never wait on a blank screen for the network: if the session check hasn't
  // answered in 4 s (API unreachable, slow network), carry on as signed out.
  // The check keeps running; when it answers, the guards move to the app.
  const [gaveUp, setGaveUp] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setGaveUp(true), 4000);
    return () => clearTimeout(timer);
  }, []);
  const sessionKnown = !isPending || gaveUp;

  useEffect(() => {
    // The animated overlay opens on exactly what the native screen shows, so hiding it here has no jump.
    if (sessionKnown && fontsReady) SplashScreen.hide();
  }, [sessionKnown, fontsReady]);

  const finishTour = useCallback(() => {
    saveTourDone();
    setTourDone(true);
  }, []);

  const signedIn = !!session;
  return { ready: sessionKnown && fontsReady, signedIn, userId: session?.user.id ?? null, seenTour: tourDone || signedIn, finishTour };
}
