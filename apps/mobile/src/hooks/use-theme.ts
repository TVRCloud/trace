import { type ColorRoles, colors } from "@trace/ui-tokens";
import { useColorScheme } from "react-native";

export type Theme = { dark: boolean; c: ColorRoles };

/** Colour roles for the system light/dark setting (ADR 0017). */
export function useTheme(): Theme {
  const dark = useColorScheme() === "dark";
  return { dark, c: dark ? colors.dark : colors.light };
}
