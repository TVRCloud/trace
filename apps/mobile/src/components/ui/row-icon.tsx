import type { LucideIcon } from "lucide-react-native";
import { View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { mixHex } from "@/utils/mix-hex";
import { withAlpha } from "@/utils/with-alpha";

/**
 * The round tinted icon at the start of a row (old RowIcon / LedgerToken):
 * the colour at 16% (20% dark) behind a glyph in that colour, a little
 * darker in light mode so it reads.
 */
export function RowIcon({ icon: Icon, color, size = 32, glyph }: { icon: LucideIcon; color: string; size?: number; glyph?: number }) {
  const { c, dark } = useTheme();
  const big = size >= 40;
  const fill = withAlpha(color, dark ? 0.2 : big ? 0.15 : 0.16);
  const ink = dark ? color : mixHex(color, c.ink.slice(0, 7), big ? 0.22 : 0.28);
  return (
    <View importantForAccessibility="no-hide-descendants" style={{ width: size, height: size, borderRadius: size / 2, backgroundColor: fill, alignItems: "center", justifyContent: "center" }}>
      <Icon size={glyph ?? (big ? 21 : 17)} color={ink} strokeWidth={2.2} />
    </View>
  );
}
