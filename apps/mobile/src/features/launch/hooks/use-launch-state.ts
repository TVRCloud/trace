import * as SplashScreen from "expo-splash-screen";
import { useCallback, useEffect, useState } from "react";
import { authClient } from "@/lib/auth-client";
import { loadTourDone, saveTourDone } from "../utils/tour-storage";

/**
 * Where the app starts (original lib/router.dart, with sign-in in place of
 * Connect): first run → the welcome tour, once → sign-up / sign-in → the app.
 * A signed-in phone counts as having seen the tour. Hides the native splash
 * once the session is known.
 */
export function useLaunchState() {
  const { data: session, isPending } = authClient.useSession();
  const [tourDone, setTourDone] = useState(loadTourDone);

  useEffect(() => {
    // The animated overlay opens on exactly what the native screen shows, so hiding it here has no jump.
    if (!isPending) SplashScreen.hide();
  }, [isPending]);

  const finishTour = useCallback(() => {
    saveTourDone();
    setTourDone(true);
  }, []);

  const signedIn = !!session;
  return { ready: !isPending, signedIn, seenTour: tourDone || signedIn, finishTour };
}
