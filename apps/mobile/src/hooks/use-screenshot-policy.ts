import * as ScreenCapture from "expo-screen-capture";
import { useEffect } from "react";

const TAG = "app-config";

/**
 * Applies the screenshots_allowed app control (ADR 0020): when an admin turns
 * it off, Android blocks screenshots and screen recording (FLAG_SECURE) and
 * hides the app in recents. Allowed by default.
 */
export function useScreenshotPolicy(allowed: boolean) {
  useEffect(() => {
    const apply = allowed ? ScreenCapture.allowScreenCaptureAsync(TAG) : ScreenCapture.preventScreenCaptureAsync(TAG);
    apply.catch(() => {
      // Not supported here: nothing to change.
    });
  }, [allowed]);
}
