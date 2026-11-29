import { radii, rowColors, space } from "@trace/ui-tokens";
import { BatteryCharging, MessageSquareText, ShieldCheck, Smartphone } from "lucide-react-native";
import { useState } from "react";
import { PermissionsAndroid, Platform, StyleSheet, Switch, View } from "react-native";
import { capture } from "trace-capture";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { GroupedSection } from "@/components/ui/grouped-section";
import { ListRow } from "@/components/ui/list-row";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { syncCaptures } from "@/lib/capture-sync";
import { Haptics } from "@/lib/haptics";
import { useCaptureStatus } from "../hooks/use-capture-status";

const RESTRICTED =
  "Android blocks this for apps installed from a download. Open App info, tap ⋮ (top right), choose Allow restricted settings, then come back and try again.";

/**
 * Bank messages (old capture settings and rationale screens): what is read
 * and what leaves the phone, the SMS and notification switches with the
 * permissions they need, the bank apps to watch, background running, and
 * messages waiting to be sent.
 */
export function CaptureScreen() {
  const { c } = useTheme();
  const { state, refresh } = useCaptureStatus();
  const [note, setNote] = useState<string>();
  const [warn, setWarn] = useState<string>();
  const [syncing, setSyncing] = useState(false);

  if (!capture || Platform.OS !== "android" || !state) {
    return (
      <LargeTitleScreen title="Bank messages" back showAlerts={false}>
        <InlineMessage message="Reading bank messages works in the Trace app installed from the download (APK), not in Expo Go." />
      </LargeTitleScreen>
    );
  }
  const module = capture;
  const s = state.status;

  async function toggleSms(on: boolean) {
    setWarn(undefined);
    if (on && !s.smsPermission) {
      const result = await PermissionsAndroid.request(PermissionsAndroid.PERMISSIONS.RECEIVE_SMS, {
        title: "Read bank SMS",
        message: "Trace reads only messages from bank senders that mention an amount. The text stays on this phone.",
        buttonPositive: "Allow",
      });
      if (result !== PermissionsAndroid.RESULTS.GRANTED) {
        Haptics.warn();
        setWarn(result === PermissionsAndroid.RESULTS.NEVER_ASK_AGAIN ? RESTRICTED : "Trace needs the SMS permission to read bank messages.");
        refresh();
        return;
      }
    }
    module.setSmsEnabled(on);
    Haptics.select();
    refresh();
  }

  function toggleNotifications(on: boolean) {
    setWarn(undefined);
    module.setNotificationEnabled(on);
    Haptics.select();
    if (on && !s.notificationAccess) module.openNotificationAccess();
    refresh();
  }

  async function sendNow() {
    setSyncing(true);
    const r = await syncCaptures();
    setSyncing(false);
    refresh();
    setNote(r.failed ? "Couldn't reach Trace. They'll go when you're back online." : r.sent ? `Sent ${r.sent}: ${r.created} added, ${r.queued} to review.` : "Nothing waiting.");
  }

  const smsBlocked = s.smsEnabled && !s.smsPermission;
  const listenerBlocked = s.notificationEnabled && !s.notificationAccess;

  return (
    <LargeTitleScreen title="Bank messages" back showAlerts={false}>
      <View style={styles.stack}>
        <Squircle radius={radii.lg} fill={c.card} style={styles.card}>
          <View style={styles.row}>
            <ShieldCheck size={22} color={c.link} />
            <Text variant="headline" style={styles.flex}>
              What Trace reads
            </Text>
          </View>
          <Text variant="bodySm" tone="ink2">
            Only bank senders (like VM-HDFCBK) and bank apps you pick, and only messages that mention an amount. OTPs are never kept. The message text stays on this phone, encrypted; Trace sends just the amount, the account's last digits and the merchant.
          </Text>
        </Squircle>

        <InlineMessage warn message={warn} />
        <InlineMessage message={note} />

        <Toggle icon={<MessageSquareText size={20} color={rowColors.green} />} title="Read bank SMS" detail={smsBlocked ? "Needs the SMS permission" : "Payment alerts from your bank"} value={s.smsEnabled} onChange={(on) => void toggleSms(on)} />
        <Toggle icon={<Smartphone size={20} color={rowColors.blue} />} title="Read bank app notifications" detail={listenerBlocked ? "Needs notification access" : "UPI and card alerts from the apps below"} value={s.notificationEnabled} onChange={toggleNotifications} />

        {smsBlocked || listenerBlocked ? (
          <Squircle radius={radii.lg} fill={c.warningSurface} style={styles.card}>
            <Text variant="bodySm" style={{ color: c.onWarningSurface }}>
              {RESTRICTED}
            </Text>
            <View style={styles.actions}>
              <Button variant="secondary" label="Open App info" onPress={module.openAppDetails} style={styles.flex} />
              {listenerBlocked ? <Button variant="secondary" label="Notification access" onPress={module.openNotificationAccess} style={styles.flex} /> : null}
            </View>
          </Squircle>
        ) : null}

        {s.notificationEnabled ? (
          <View style={styles.group}>
            <Text variant="headline">Bank apps</Text>
            <Squircle radius={radii.lg} fill={c.card} style={styles.list}>
              {state.apps
                .filter((a) => a.installed)
                .map((a) => (
                  <View key={a.packageName} style={styles.appRow}>
                    <Text variant="body" style={styles.flex} numberOfLines={1}>
                      {a.label}
                    </Text>
                    <Switch
                      value={a.picked}
                      trackColor={{ true: c.hero }}
                      onValueChange={(on) => {
                        const picked = state.apps.filter((x) => (x.packageName === a.packageName ? on : x.picked)).map((x) => x.packageName);
                        module.setBankApps(picked);
                        refresh();
                      }}
                    />
                  </View>
                ))}
              {state.apps.every((a) => !a.installed) ? (
                <Text variant="bodySm" tone="ink2" style={styles.pad}>
                  None of the bank apps Trace knows are on this phone. Bank SMS still work.
                </Text>
              ) : null}
            </Squircle>
          </View>
        ) : null}

        {!s.batteryUnrestricted && (s.smsEnabled || s.notificationEnabled) ? (
          <GroupedSection>
            <ListRow icon={BatteryCharging} tint={rowColors.amber} title="Let Trace run in the background" detail="So payments arrive even when the app is closed" onPress={module.openBatterySettings} />
          </GroupedSection>
        ) : null}

        <Squircle radius={radii.lg} fill={c.card} style={styles.card}>
          <Text variant="headline">{s.waiting ? `${s.waiting} waiting to send` : "Nothing waiting to send"}</Text>
          <Text variant="bodySm" tone="ink2">
            Messages are sent right after they arrive, and whenever you open Trace.
          </Text>
          <Button variant="secondary" label="Send now" loading={syncing} onPress={() => void sendNow()} />
        </Squircle>
      </View>
    </LargeTitleScreen>
  );
}

function Toggle({ icon, title, detail, value, onChange }: { icon: React.ReactNode; title: string; detail: string; value: boolean; onChange: (on: boolean) => void }) {
  const { c } = useTheme();
  return (
    <Squircle radius={radii.lg} fill={c.card} style={styles.toggle}>
      {icon}
      <View style={styles.flex}>
        <Text variant="body">{title}</Text>
        <Text variant="footnote" tone="ink2">
          {detail}
        </Text>
      </View>
      <Switch value={value} onValueChange={onChange} trackColor={{ true: c.hero }} accessibilityLabel={title} />
    </Squircle>
  );
}

const styles = StyleSheet.create({
  stack: { gap: space.m },
  card: { padding: space.gutter, gap: space.s },
  row: { flexDirection: "row", alignItems: "center", gap: space.s },
  flex: { flex: 1 },
  toggle: { flexDirection: "row", alignItems: "center", gap: space.m, padding: space.gutter, minHeight: 64 },
  actions: { flexDirection: "row", gap: space.s },
  group: { gap: space.s },
  list: { paddingVertical: space.xs },
  appRow: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 52, paddingHorizontal: space.gutter },
  pad: { padding: space.gutter },
});
