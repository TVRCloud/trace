import type { Category, CategoryIcon } from "@trace/shared/categories";
import { rowColors } from "@trace/ui-tokens";
import {
  ArrowDownLeft,
  ArrowLeftRight,
  Baby,
  BriefcaseBusiness,
  Car,
  Clapperboard,
  Coffee,
  Dumbbell,
  Fuel,
  Gift,
  GraduationCap,
  HeartPulse,
  House,
  type LucideIcon,
  PawPrint,
  Plane,
  Receipt,
  Repeat,
  Shirt,
  ShoppingBag,
  ShoppingBasket,
  Smartphone,
  Tag,
  UtensilsCrossed,
  Zap,
} from "lucide-react-native";
import { View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { mixHex } from "@/utils/mix-hex";
import { withAlpha } from "@/utils/with-alpha";

/** Lucide icon for each category icon key (same keys as the web). */
export const CATEGORY_ICON_COMPONENTS: Record<CategoryIcon, LucideIcon> = {
  utensils: UtensilsCrossed,
  basket: ShoppingBasket,
  bag: ShoppingBag,
  car: Car,
  fuel: Fuel,
  plane: Plane,
  film: Clapperboard,
  repeat: Repeat,
  receipt: Receipt,
  zap: Zap,
  home: House,
  heart: HeartPulse,
  school: GraduationCap,
  gift: Gift,
  shirt: Shirt,
  phone: Smartphone,
  paw: PawPrint,
  dumbbell: Dumbbell,
  coffee: Coffee,
  baby: Baby,
  briefcase: BriefcaseBusiness,
  "arrow-down": ArrowDownLeft,
  tag: Tag,
};

/**
 * A category's token, tinted as in the old app: the colour at 15% (20% dark)
 * behind a glyph in that colour (a little darker in light mode). `circle`
 * is the LedgerToken on rows; `tile` is the rounded-square CategoryTile.
 * Transfers draw the graphite swap.
 */
export function CategoryToken({
  category,
  transfer = false,
  size = 44,
  shape = "circle",
}: {
  category?: Pick<Category, "icon" | "color"> | null;
  transfer?: boolean;
  size?: number;
  shape?: "circle" | "tile";
}) {
  const { c, dark } = useTheme();
  const Icon = transfer ? ArrowLeftRight : CATEGORY_ICON_COMPONENTS[category?.icon ?? "tag"];
  const tone = rowColors[transfer ? "graphite" : (category?.color ?? "graphite")];
  const tile = shape === "tile";
  const fill = withAlpha(tone, dark ? 0.2 : tile ? 0.14 : 0.15);
  const glyph = tile || dark ? tone : mixHex(tone, c.ink.slice(0, 7), 0.22);
  return (
    <View
      importantForAccessibility="no-hide-descendants"
      style={{ width: size, height: size, borderRadius: tile ? size * 0.32 : size / 2, backgroundColor: fill, alignItems: "center", justifyContent: "center" }}
    >
      <Icon size={tile ? size * 0.5 : Math.round(size * 0.48)} color={glyph} strokeWidth={2.2} />
    </View>
  );
}
