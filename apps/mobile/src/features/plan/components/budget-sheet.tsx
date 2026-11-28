import { useQuery } from "@tanstack/react-query";
import { ALERT_MAX, ALERT_MIN, type Budget, createBudgetSchema } from "@trace/shared/budgets";
import { pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { amountInputValue, parseAmount } from "@trace/shared/money";
import { monthName } from "@trace/shared/transactions";
import { radii, space } from "@trace/ui-tokens";
import { Minus, Plus } from "lucide-react-native";
import { useRef, useState } from "react";
import { Modal, Pressable, ScrollView, StyleSheet, Switch, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { CategoryToken } from "@/components/brand/category-token";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { TextField } from "@/components/ui/text-field";
import { useTheme } from "@/hooks/use-theme";
import { categoriesQuery } from "@/lib/categories";
import { Haptics } from "@/lib/haptics";
import { useBudgetActions } from "../hooks/use-budget-actions";

export type SheetState = { mode: "create"; month: string; taken: string[] } | { mode: "edit"; budget: Budget } | null;

/** Add or edit a budget (old budget sheet): limit, category grid, "Warn me at", carry over, Active; delete when editing. */
export function BudgetSheet({ state, onClose }: { state: SheetState; onClose: () => void }) {
  return (
    <Modal visible={!!state} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      {state ? <Body key={state.mode === "edit" ? state.budget.id : state.month} state={state} onClose={onClose} /> : null}
    </Modal>
  );
}

function Body({ state, onClose }: { state: NonNullable<SheetState>; onClose: () => void }) {
  const { c } = useTheme();
  const insets = useSafeAreaInsets();
  const editing = state.mode === "edit" ? state.budget : null;
  const month = editing?.month ?? (state.mode === "create" ? state.month : "");
  const categories = useQuery(categoriesQuery);
  const all = categories.data ?? [];
  const options = pickable(all, "expense").filter((x) => editing || (state.mode === "create" && !state.taken.includes(x.id)));
  const [categoryId, setCategoryId] = useState(editing?.categoryId ?? "");
  const [amount, setAmount] = useState(editing ? amountInputValue(editing.amount) : "");
  const [alert, setAlert] = useState(editing?.alertPercent ?? 80);
  const [rollover, setRollover] = useState(editing?.rollover ?? false);
  const [active, setActive] = useState(editing?.active ?? true);
  const [error, setError] = useState<string>();
  const id = useRef(newId());
  const { create, update, remove } = useBudgetActions();
  const category = all.find((x) => x.id === categoryId);
  const [y, m] = month.split("-").map(Number);

  async function save() {
    setError(undefined);
    const input = { id: id.current, categoryId, month, amount: parseAmount(amount) ?? 0, alertPercent: alert, rollover, active };
    const parsed = createBudgetSchema.safeParse(input);
    if (!parsed.success) {
      Haptics.warn();
      return setError(parsed.error.issues[0]?.message);
    }
    try {
      if (editing) await update.mutateAsync({ id: editing.id, input: { amount: input.amount, alertPercent: alert, rollover, active } });
      else await create.mutateAsync(input);
      Haptics.success();
      onClose();
    } catch (e) {
      Haptics.warn();
      setError(e instanceof Error ? e.message : "Couldn't save. Try again.");
    }
  }

  const step = (by: number) => {
    Haptics.select();
    setAlert((a) => Math.min(ALERT_MAX, Math.max(ALERT_MIN, a + by)));
  };

  return (
    <View style={[styles.fill, { backgroundColor: c.bg, paddingBottom: Math.max(insets.bottom, space.gutter) }]}>
      <View style={styles.header}>
        <Button variant="text" label="Cancel" onPress={onClose} />
        <Text variant="headline">{editing ? `Edit ${category?.name ?? "budget"}` : "New budget"}</Text>
        {editing ? (
          <Button
            variant="text"
            label="Delete"
            onPress={() => {
              remove.mutate(editing);
              onClose();
            }}
          />
        ) : (
          <View style={styles.side} />
        )}
      </View>
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <View style={styles.hero}>
          <CategoryToken category={category} size={56} />
          <View style={styles.flex}>
            <TextField label={`Monthly limit for ${monthName(m ?? 1)} ${y}`} value={amount} keyboardType="decimal-pad" placeholder="₹ 5000" autoFocus onChangeText={(t) => setAmount(t.replace(/[^\d.]/g, ""))} />
          </View>
        </View>
        {editing ? null : (
          <View style={styles.grid}>
            {options.map((x) => (
              <Pressable key={x.id} accessibilityRole="radio" accessibilityLabel={x.name} accessibilityState={{ checked: x.id === categoryId }} onPress={() => { Haptics.select(); setCategoryId(x.id); }} style={styles.cell}>
                <View style={[styles.ring, { borderColor: x.id === categoryId ? c.ink : "transparent" }]}>
                  <CategoryToken category={x} size={44} />
                </View>
                <Text variant="caption" tone={x.id === categoryId ? "ink" : "ink2"} numberOfLines={1}>
                  {x.name}
                </Text>
              </Pressable>
            ))}
          </View>
        )}
        <Squircle radius={radii.lg} fill={c.card} style={styles.well}>
          <View style={styles.row}>
            <Text variant="body" style={styles.flex}>
              Warn me at {alert}% of the limit
            </Text>
            <Pressable accessibilityRole="button" accessibilityLabel="Lower" onPress={() => step(-5)} style={[styles.stepper, { backgroundColor: c.card2 }]}>
              <Minus size={18} color={c.ink} />
            </Pressable>
            <Pressable accessibilityRole="button" accessibilityLabel="Higher" onPress={() => step(5)} style={[styles.stepper, { backgroundColor: c.card2 }]}>
              <Plus size={18} color={c.ink} />
            </Pressable>
          </View>
          <View style={styles.row}>
            <View style={styles.flex}>
              <Text variant="body">Carry over what is left</Text>
              <Text variant="footnote" tone="ink2">
                Last month's leftover adds to this month
              </Text>
            </View>
            <Switch value={rollover} onValueChange={setRollover} trackColor={{ true: c.hero }} />
          </View>
          <View style={styles.row}>
            <View style={styles.flex}>
              <Text variant="body">Active</Text>
              <Text variant="footnote" tone="ink2">
                Off pauses alerts for this budget
              </Text>
            </View>
            <Switch value={active} onValueChange={setActive} trackColor={{ true: c.hero }} />
          </View>
        </Squircle>
        <InlineMessage warn message={error} />
      </ScrollView>
      <View style={styles.actions}>
        <Button label={editing ? "Save changes" : "Add budget"} loading={create.isPending || update.isPending} onPress={() => void save()} />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  header: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingHorizontal: space.s, paddingTop: space.m },
  side: { width: 72 },
  content: { padding: space.gutter, gap: space.l },
  hero: { flexDirection: "row", alignItems: "flex-end", gap: space.m },
  flex: { flex: 1 },
  grid: { flexDirection: "row", flexWrap: "wrap" },
  cell: { width: "25%", alignItems: "center", paddingVertical: space.s, gap: space.xs },
  ring: { padding: 2, borderRadius: 26, borderWidth: 2 },
  well: { padding: space.gutter, gap: space.m },
  row: { flexDirection: "row", alignItems: "center", gap: space.s, minHeight: 44 },
  stepper: { width: 40, height: 40, borderRadius: 20, alignItems: "center", justifyContent: "center" },
  actions: { paddingHorizontal: space.gutter },
});
