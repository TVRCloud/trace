import { StyleSheet, View } from "react-native";
import { Button } from "@/components/ui/button";
import { Text } from "@/components/ui/text";
import type { AuthMode } from "./auth-screen";

/** "New to Trace? Create account" under the main button: the switch between signing in and creating an account. */
export function ModeLink({ mode, onModeChange }: { mode: AuthMode; onModeChange: (mode: AuthMode) => void }) {
  const signIn = mode === "sign-in";
  return (
    <View style={styles.row}>
      <Text variant="bodySm" tone="ink2">
        {signIn ? "New to Trace?" : "Already have an account?"}
      </Text>
      <Button variant="text" label={signIn ? "Create account" : "Sign in"} onPress={() => onModeChange(signIn ? "sign-up" : "sign-in")} />
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", justifyContent: "center" },
});
