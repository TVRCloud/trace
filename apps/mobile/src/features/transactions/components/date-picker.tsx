import { addDays, localDate } from "@trace/shared/accounts";
import { addMonths, daysInMonth, weekday } from "@trace/shared/dates";
import { monthName } from "@trace/shared/transactions";
import { space } from "@trace/ui-tokens";
import { ChevronLeft, ChevronRight } from "lucide-react-native";
import { useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { AppSheet } from "@/components/ui/app-sheet";
import { Button } from "@/components/ui/button";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";

const LETTERS = ["S", "M", "T", "W", "T", "F", "S"];

/** Pick a day (old date wheel, as a month grid): up to today, week starting on your setting. */
export function DatePicker({
  open,
  value,
  weekStartsOn,
  onPick,
  onClose,
}: {
  open: boolean;
  value: string;
  weekStartsOn: number;
  onPick: (date: string) => void;
  onClose: () => void;
}) {
  const { c } = useTheme();
  const today = localDate();
  const [month, setMonth] = useState(value.slice(0, 7));
  const first = `${month}-01`;
  const lead = (weekday(first) - weekStartsOn + 7) % 7;
  const days = Array.from({ length: daysInMonth(first) }, (_, i) => addDays(first, i));
  const cells: (string | null)[] = [...Array<null>(lead).fill(null), ...days];
  const [y, m] = month.split("-").map(Number);

  return (
    <AppSheet open={open} onClose={onClose} title="Date" size="content">
      <View style={styles.card}>
        <View style={styles.bar}>
          <Pressable accessibilityRole="button" accessibilityLabel="Previous month" hitSlop={8} onPress={() => setMonth(addMonths(month, -1))} style={styles.nav}>
            <ChevronLeft size={22} color={c.ink} />
          </Pressable>
          <Text variant="headline">
            {monthName(m ?? 1)} {y}
          </Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Next month"
            hitSlop={8}
            disabled={month >= today.slice(0, 7)}
            onPress={() => setMonth(addMonths(month, 1))}
            style={[styles.nav, month >= today.slice(0, 7) && styles.dim]}
          >
            <ChevronRight size={22} color={c.ink} />
          </Pressable>
        </View>
        <View style={styles.grid}>
          {Array.from({ length: 7 }, (_, i) => LETTERS[(i + weekStartsOn) % 7]).map((l, i) => (
            <Text key={i} variant="caption" tone="ink3" style={styles.head}>
              {l}
            </Text>
          ))}
          {cells.map((d, i) =>
            d ? (
              <Pressable
                key={d}
                accessibilityRole="button"
                accessibilityState={{ selected: d === value, disabled: d > today }}
                disabled={d > today}
                onPress={() => {
                  Haptics.select();
                  onPick(d);
                  onClose();
                }}
                style={styles.cell}
              >
                <View style={[styles.day, d === value && { backgroundColor: c.primary }, d === today && d !== value && { borderColor: c.link, borderWidth: 1 }]}>
                  <Text variant="body" style={{ color: d === value ? c.onPrimary : d > today ? c.ink3 : c.ink }}>
                    {Number(d.slice(8))}
                  </Text>
                </View>
              </Pressable>
            ) : (
              <View key={`blank-${i}`} style={styles.cell} />
            ),
          )}
        </View>
        <View style={styles.quick}>
          <Button variant="secondary" label="Today" onPress={() => { onPick(today); onClose(); }} style={styles.flex} />
          <Button variant="secondary" label="Yesterday" onPress={() => { onPick(addDays(today, -1)); onClose(); }} style={styles.flex} />
        </View>
      </View>
    </AppSheet>
  );
}

const styles = StyleSheet.create({
  card: { paddingHorizontal: space.gutter, paddingBottom: space.gutter, gap: space.m },
  bar: { flexDirection: "row", alignItems: "center", justifyContent: "space-between" },
  nav: { width: 44, height: 44, alignItems: "center", justifyContent: "center" },
  dim: { opacity: 0.3 },
  grid: { flexDirection: "row", flexWrap: "wrap" },
  head: { width: "14.285%", textAlign: "center", paddingBottom: space.xs },
  cell: { width: "14.285%", aspectRatio: 1, alignItems: "center", justifyContent: "center" },
  day: { width: 40, height: 40, borderRadius: 20, alignItems: "center", justifyContent: "center" },
  quick: { flexDirection: "row", gap: space.s },
  flex: { flex: 1 },
});
