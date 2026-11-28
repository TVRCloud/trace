// The app's font files, by family name. Builds embed them (expo-font plugin in
// app.json); Expo Go can't, so the launch hook also loads them at runtime.
export const FONT_FILES = {
  "Inter-Regular": require("../../assets/fonts/Inter-Regular.ttf"),
  "Inter-Medium": require("../../assets/fonts/Inter-Medium.ttf"),
  "Inter-SemiBold": require("../../assets/fonts/Inter-SemiBold.ttf"),
  "Inter-Bold": require("../../assets/fonts/Inter-Bold.ttf"),
  "BricolageGrotesque-SemiBold": require("../../assets/fonts/BricolageGrotesque-SemiBold.ttf"),
  "BricolageGrotesque-Bold": require("../../assets/fonts/BricolageGrotesque-Bold.ttf"),
  "BricolageGrotesqueDisplay-SemiBold": require("../../assets/fonts/BricolageGrotesqueDisplay-SemiBold.ttf"),
  "BricolageGrotesqueDisplay-Bold": require("../../assets/fonts/BricolageGrotesqueDisplay-Bold.ttf"),
} as const;
