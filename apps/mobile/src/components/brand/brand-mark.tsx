import { brandGradient, fixed } from "@trace/ui-tokens";
import { View } from "react-native";
import Animated, { type SharedValue, useAnimatedStyle } from "react-native-reanimated";
import Svg, { Circle, ClipPath, Defs, LinearGradient, Path, RadialGradient, Rect, Stop } from "react-native-svg";

// The app mark (original lib/shared/brand_mark.dart): a brand-gradient
// squircle holding an open ring (a spending ring that's never quite full) and
// a centre dot. Drawn, not an image, so it's crisp at any size; the ring can
// turn (the splash spins it once). Matches assets/splash-mark.png.

const S = 100;
const STROKE = S * 0.085;
const R = S * 0.27 - STROKE / 2;
const START = (-70 * Math.PI) / 180;
const SWEEP = (265 * Math.PI) / 180;
const C = S / 2;
const ARC = `M ${C + R * Math.cos(START)} ${C + R * Math.sin(START)} A ${R} ${R} 0 1 1 ${C + R * Math.cos(START + SWEEP)} ${C + R * Math.sin(START + SWEEP)}`;

export function BrandMark({ size = 128, ringTurns }: { size?: number; ringTurns?: SharedValue<number> }) {
  const ringStyle = useAnimatedStyle(() => ({ transform: [{ rotate: `${(ringTurns?.value ?? 0) * 360}deg` }] }));
  return (
    <View style={{ width: size, height: size }} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      <Svg width={size} height={size} viewBox={`0 0 ${S} ${S}`}>
        <Defs>
          <LinearGradient id="g" x1="0" y1="0" x2="1" y2="1">
            {brandGradient.map((color, i) => (
              <Stop key={color} offset={i / (brandGradient.length - 1)} stopColor={color} />
            ))}
          </LinearGradient>
          <RadialGradient id="w" cx="95" cy="0" r="70" gradientUnits="userSpaceOnUse">
            <Stop offset="0" stopColor={fixed.white} stopOpacity={0.3} />
            <Stop offset="1" stopColor={fixed.white} stopOpacity={0} />
          </RadialGradient>
          <RadialGradient id="v" cx="0" cy="100" r="60" gradientUnits="userSpaceOnUse">
            <Stop offset="0" stopColor={fixed.glowViolet} stopOpacity={0.5} />
            <Stop offset="1" stopColor={fixed.glowViolet} stopOpacity={0} />
          </RadialGradient>
          <ClipPath id="c">
            <Rect width={S} height={S} rx={S * 0.225} />
          </ClipPath>
        </Defs>
        <Rect width={S} height={S} rx={S * 0.225} fill="url(#g)" />
        <Rect width={S} height={S} fill="url(#w)" clipPath="url(#c)" />
        <Rect width={S} height={S} fill="url(#v)" clipPath="url(#c)" />
        <Circle cx={C} cy={C} r={S * 0.05} fill={fixed.white} fillOpacity={0.92} />
      </Svg>
      <Animated.View style={[{ position: "absolute", width: size, height: size }, ringStyle]}>
        <Svg width={size} height={size} viewBox={`0 0 ${S} ${S}`}>
          <Path d={ARC} fill="none" stroke={fixed.white} strokeWidth={STROKE} strokeLinecap="round" />
        </Svg>
      </Animated.View>
    </View>
  );
}
