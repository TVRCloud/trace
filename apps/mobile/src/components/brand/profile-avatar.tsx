import { avatarGradientFor, fixed } from "@trace/ui-tokens";
import { User } from "lucide-react-native";
import { Text, View } from "react-native";
import Svg, { Defs, LinearGradient, Rect, Stop } from "react-native-svg";

/**
 * The person's initial on a round disc with a gradient picked from the name
 * (same name, same colour). A thin light ring keeps it apart from a dark bar.
 */
export function ProfileAvatar({ name, size = 44 }: { name: string; size?: number }) {
  const [from, to] = avatarGradientFor(name);
  const initial = name.trim().charAt(0).toUpperCase();
  return (
    <View style={{ width: size, height: size, borderRadius: size / 2, overflow: "hidden", alignItems: "center", justifyContent: "center" }}>
      <Svg width={size} height={size} style={{ position: "absolute" }}>
        <Defs>
          <LinearGradient id="a" x1="0" y1="0" x2="1" y2="1">
            <Stop offset="0" stopColor={from} />
            <Stop offset="1" stopColor={to} />
          </LinearGradient>
        </Defs>
        <Rect width={size} height={size} fill="url(#a)" />
      </Svg>
      {initial ? (
        <Text allowFontScaling={false} style={{ color: fixed.white, fontSize: size * 0.42, fontFamily: "Inter-SemiBold" }}>
          {initial}
        </Text>
      ) : (
        <User size={size * 0.5} color={fixed.white} />
      )}
      <View
        pointerEvents="none"
        style={{ position: "absolute", width: size, height: size, borderRadius: size / 2, borderWidth: 1, borderColor: "rgba(255,255,255,0.35)" }}
      />
    </View>
  );
}
