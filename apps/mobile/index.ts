import { AppRegistry } from "react-native";
import { syncCaptures } from "@/lib/capture-sync";

// The background task the capture module starts after a bank message arrives
// (ADR 0025). It must be registered before the app loads, so it lives here,
// in the entry file, ahead of expo-router.
AppRegistry.registerHeadlessTask("TraceCaptureSync", () => async () => {
  await syncCaptures();
});

import "expo-router/entry";
