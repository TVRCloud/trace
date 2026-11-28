import { type ColorRoles, colors } from "@trace/ui-tokens";
import { useContext } from "react";
import { useColorScheme } from "react-native";
import { SchemeContext } from "@/theme/scheme-context";

export type Theme = { dark: boolean; c: ColorRoles };

/** Colour roles for the system light/dark setting (ADR 0017), unless a parent forces one (`SchemeContext`). */
export function useTheme(): Theme {
  const system = useColorScheme();
  const forced = useContext(SchemeContext);
  const dark = (forced ?? system) === "dark";
  return { dark, c: dark ? colors.dark : colors.light };
}
