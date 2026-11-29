import { radii } from "@trace/ui-tokens";
import { CircleX, Search } from "lucide-react-native";
import { Pressable, StyleSheet, TextInput, View } from "react-native";
import { useTheme } from "@/hooks/use-theme";
import { textStyle } from "@/theme/typography";

/** The search box (old theme input): card fill, radius 22, about 56 tall, search icon, clear button. */
export function SearchField({ value, onChangeText, placeholder }: { value: string; onChangeText: (t: string) => void; placeholder: string }) {
  const { c } = useTheme();
  return (
    <View style={[styles.box, { backgroundColor: c.card }]}>
      <Search size={22} color={c.ink2} />
      <TextInput
        value={value}
        onChangeText={onChangeText}
        placeholder={placeholder}
        placeholderTextColor={c.ink2}
        accessibilityLabel={placeholder}
        autoCorrect={false}
        returnKeyType="search"
        underlineColorAndroid="transparent"
        selectionColor={c.hero}
        style={[textStyle("body"), styles.input, { color: c.ink }]}
      />
      {value ? (
        <Pressable accessibilityRole="button" accessibilityLabel="Clear search" hitSlop={8} onPress={() => onChangeText("")}>
          <CircleX size={20} color={c.ink3} />
        </Pressable>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  box: { flex: 1, flexDirection: "row", alignItems: "center", gap: 12, minHeight: 56, borderRadius: radii.row, paddingHorizontal: 16 },
  input: { flex: 1, paddingVertical: 0, backgroundColor: "transparent" },
});
