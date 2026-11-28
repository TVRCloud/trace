import * as ExpoHaptics from "expo-haptics";
import { Platform } from "react-native";

// Haptics only on meaningful moments (design rule 7), as in the original app:
// a tick for selection, a click for success. On Android, the system haptic
// constants (no VIBRATE permission, consistent across phones).
export const Haptics = {
  select() {
    if (Platform.OS === "android") void ExpoHaptics.performAndroidHapticsAsync(ExpoHaptics.AndroidHaptics.Segment_Tick);
    else void ExpoHaptics.selectionAsync();
  },
  success() {
    if (Platform.OS === "android") void ExpoHaptics.performAndroidHapticsAsync(ExpoHaptics.AndroidHaptics.Confirm);
    else void ExpoHaptics.notificationAsync(ExpoHaptics.NotificationFeedbackType.Success);
  },
  warn() {
    if (Platform.OS === "android") void ExpoHaptics.performAndroidHapticsAsync(ExpoHaptics.AndroidHaptics.Reject);
    else void ExpoHaptics.notificationAsync(ExpoHaptics.NotificationFeedbackType.Warning);
  },
};
