import { radii, space } from "@trace/ui-tokens";
import { Download, ShieldCheck } from "lucide-react-native";
import { ScrollView, StyleSheet, View } from "react-native";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { AppSheet } from "@/components/ui/app-sheet";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { useAppUpdate } from "../hooks/use-app-update";
import { formatSize } from "../utils/update-rules";

/**
 * The update sheet (original UpdateSheet): what's new, why Android asks to
 * allow installs, download with progress and cancel, then Android's own
 * install prompt. Every phase is in plain words.
 */
export function UpdateSheet() {
  const { c } = useTheme();
  const { latest, phase, sheetOpen, closeSheet, dismiss, download, cancel, openPermission } = useAppUpdate();
  if (!latest) return null;
  const busy = phase.kind === "downloading" || phase.kind === "installing";
  const size = formatSize(latest.size);

  return (
    <AppSheet open={sheetOpen} onClose={busy ? cancel : closeSheet} canClose={() => !busy} size="content">
      <View style={styles.sheet}>
        <View style={styles.head}>
          <View style={[styles.icon, { backgroundColor: c.card2 }]}>
            <Download size={22} color={c.link} />
          </View>
          <View style={styles.fill}>
            <Text variant="title3" accessibilityRole="header">
              Trace {latest.version} is ready
            </Text>
            <Text variant="footnote" tone="ink2">
              {size ? `${size} · ` : ""}Your data stays as it is.
            </Text>
          </View>
        </View>

        {latest.notes ? (
          <ScrollView style={styles.notes} contentContainerStyle={styles.notesInner}>
            <Text variant="subhead">What's new</Text>
            <Text variant="bodySm" tone="ink2">
              {latest.notes.trim()}
            </Text>
          </ScrollView>
        ) : null}

        <View style={[styles.why, { backgroundColor: c.card2 }]}>
          <ShieldCheck size={18} color={c.income} />
          <Text variant="footnote" tone="ink2" style={styles.fill}>
            The file is checked against the release before installing. The first time, Android asks you to allow installs from Trace; allow
            it, come back, and tap Install again.{" "}
            <Text variant="footnote" tone="link" onPress={openPermission} accessibilityRole="link">
              Open that setting
            </Text>
          </Text>
        </View>

        {phase.kind === "failed" ? <InlineMessage message={phase.message} warn /> : null}

        {phase.kind === "downloading" ? (
          <View style={styles.progressWrap} accessible accessibilityRole="progressbar" accessibilityValue={{ min: 0, max: 100, now: Math.round(phase.progress * 100) }}>
            <View style={[styles.track, { backgroundColor: c.card2 }]}>
              <View style={[styles.bar, { backgroundColor: c.hero, width: `${Math.round(phase.progress * 100)}%` }]} />
            </View>
            <Text variant="footnote" tone="ink2">
              Downloading… {Math.round(phase.progress * 100)}%
            </Text>
          </View>
        ) : null}
        {phase.kind === "installing" ? (
          <Text variant="footnote" tone="ink2" accessibilityLiveRegion="polite">
            Opening Android's installer…
          </Text>
        ) : null}

        <View style={styles.actions}>
          {phase.kind === "downloading" ? (
            <Button variant="secondary" label="Cancel download" onPress={cancel} />
          ) : (
            <>
              <Button label={phase.kind === "failed" ? "Try again" : "Download and install"} loading={phase.kind === "installing"} onPress={download} />
              <Button variant="text" label="Not now" onPress={dismiss} disabled={busy} />
            </>
          )}
        </View>
      </View>
    </AppSheet>
  );
}

const styles = StyleSheet.create({
  sheet: { paddingHorizontal: space.l, paddingTop: space.s, paddingBottom: space.l, gap: space.m },
  head: { flexDirection: "row", alignItems: "center", gap: space.m },
  icon: { width: 44, height: 44, borderRadius: 22, alignItems: "center", justifyContent: "center" },
  fill: { flex: 1 },
  notes: { maxHeight: 180 },
  notesInner: { gap: space.xs },
  why: { flexDirection: "row", gap: space.s, padding: space.m, borderRadius: radii.md },
  progressWrap: { gap: space.xs },
  track: { height: 6, borderRadius: 3, overflow: "hidden" },
  bar: { height: "100%", borderRadius: 3 },
  actions: { gap: space.xs },
});
