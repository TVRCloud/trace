import { useQuery } from "@tanstack/react-query";
import { CURRENCIES, CURRENCY_NAMES, WEEK_STARTS, timeZoneLabel, timeZones } from "@trace/shared/settings";
import { radii, space } from "@trace/ui-tokens";
import { Check, Search } from "lucide-react-native";
import { useMemo, useState } from "react";
import { FlatList, Modal, Pressable, StyleSheet, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { TextField } from "@/components/ui/text-field";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { settingsQuery } from "@/lib/settings";
import { useSaveSettings } from "../hooks/use-save-settings";

/** Preferences (pushed from Profile): currency, week start and time zone; each saves on change. */
export function PreferencesScreen() {
  const { c } = useTheme();
  const query = useQuery(settingsQuery);
  const [error, setError] = useState<string>();
  const save = useSaveSettings(setError);
  const [picking, setPicking] = useState(false);
  const device = Intl.DateTimeFormat().resolvedOptions().timeZone;
  const s = query.data;

  return (
    <LargeTitleScreen title="Preferences" back showAlerts={false}>
      {!s ? (
        query.isError ? (
          <View style={styles.stack}>
            <InlineMessage warn message="Your settings didn't load. Check your connection and try again." />
            <Button variant="secondary" label="Try again" onPress={() => void query.refetch()} />
          </View>
        ) : (
          <Squircle radius={radii.lg} fill={c.card} style={{ height: 320 }} />
        )
      ) : (
        <View style={styles.stack}>
          <InlineMessage warn message={error} />
          <View style={styles.group}>
            <Text variant="headline">Currency</Text>
            <Text variant="footnote" tone="ink2">
              {s.currencyLocked ? "Fixed once you have money in the app" : "Totals are counted in this currency"}
            </Text>
            <Squircle radius={radii.lg} fill={c.card} style={styles.card}>
              {CURRENCIES.map((code) => {
                const selected = code === s.baseCurrency;
                const disabled = s.currencyLocked && !selected;
                return (
                  <Pressable
                    key={code}
                    accessibilityRole="radio"
                    accessibilityState={{ checked: selected, disabled }}
                    disabled={disabled}
                    onPress={() => {
                      Haptics.select();
                      save.mutate({ baseCurrency: code });
                    }}
                    style={({ pressed }) => [styles.row, pressed && { backgroundColor: c.card2 }, disabled && styles.dim]}
                  >
                    <Text variant="body" style={styles.flex}>
                      {CURRENCY_NAMES[code]}
                    </Text>
                    <Text variant="footnote" tone="ink2">
                      {code}
                    </Text>
                    {selected ? <Check size={20} color={c.link} /> : <View style={styles.checkSpace} />}
                  </Pressable>
                );
              })}
            </Squircle>
          </View>

          <View style={styles.group}>
            <Text variant="headline">Week starts on</Text>
            <SegmentedControl
              options={WEEK_STARTS.map((d) => ({ value: String(d.value), label: d.label }))}
              value={String(s.weekStartsOn)}
              onChange={(v) => save.mutate({ weekStartsOn: Number(v) })}
            />
          </View>

          <View style={styles.group}>
            <Text variant="headline">Time zone</Text>
            <Text variant="footnote" tone="ink2">
              Where your day starts, for today's and this week's totals
            </Text>
            <Button variant="secondary" label={timeZoneLabel(s.timezone)} onPress={() => setPicking(true)} />
            {device && device !== s.timezone ? (
              <Button variant="text" label={`Use this phone's: ${timeZoneLabel(device)}`} onPress={() => save.mutate({ timezone: device })} />
            ) : null}
          </View>
          <ZonePicker
            open={picking}
            current={s.timezone}
            onClose={() => setPicking(false)}
            onPick={(zone) => {
              setPicking(false);
              save.mutate({ timezone: zone });
            }}
          />
        </View>
      )}
    </LargeTitleScreen>
  );
}

function ZonePicker({ open, current, onClose, onPick }: { open: boolean; current: string; onClose: () => void; onPick: (zone: string) => void }) {
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  const [search, setSearch] = useState("");
  const zones = useMemo(() => timeZones([current]), [current]);
  const shown = zones.filter((z) => timeZoneLabel(z).toLowerCase().includes(search.trim().toLowerCase()));
  return (
    <Modal visible={open} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <View style={[styles.flex, { backgroundColor: c.bg, paddingTop: space.l, paddingBottom: insets.bottom }]}>
        <View style={styles.modalHeader}>
          <Text variant="headline">Time zone</Text>
          <Button variant="text" label="Done" onPress={onClose} />
        </View>
        <View style={styles.searchWrap}>
          <TextField label="Search" hideLabel icon={Search} placeholder="Search cities" value={search} onChangeText={setSearch} autoCorrect={false} />
        </View>
        <FlatList
          data={shown}
          keyExtractor={(z) => z}
          keyboardShouldPersistTaps="handled"
          renderItem={({ item }) => (
            <Pressable accessibilityRole="radio" accessibilityState={{ checked: item === current }} onPress={() => onPick(item)} style={({ pressed }) => [styles.row, pressed && { backgroundColor: c.card2 }]}>
              <Text variant="body" style={styles.flex}>
                {timeZoneLabel(item)}
              </Text>
              {item === current ? <Check size={20} color={c.link} /> : null}
            </Pressable>
          )}
        />
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  stack: { gap: space.l },
  group: { gap: space.s },
  card: { paddingVertical: space.xs },
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 52, paddingHorizontal: space.gutter },
  flex: { flex: 1 },
  dim: { opacity: 0.5 },
  checkSpace: { width: 20 },
  modalHeader: { flexDirection: "row", justifyContent: "space-between", alignItems: "center", paddingHorizontal: space.gutter },
  searchWrap: { padding: space.gutter },
});
