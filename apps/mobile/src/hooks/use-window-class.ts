import { useWindowDimensions } from "react-native";
import { windowClassFor } from "@/utils/window-class";

/** The current window class and whether tabs go in a side rail (600 wide and up). */
export function useWindowClass() {
  const { width } = useWindowDimensions();
  const windowClass = windowClassFor(width);
  return { windowClass, hasRail: windowClass !== "compact" };
}
