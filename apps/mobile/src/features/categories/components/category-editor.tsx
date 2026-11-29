import { ACCOUNT_SWATCHES, type AccountColor } from "@trace/shared/accounts";
import { CATEGORY_ICONS, CATEGORY_NAME_MAX, type Category, type CategoryIcon, type CategoryKind, createCategorySchema } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { fixed, rowColors, space } from "@trace/ui-tokens";
import { Check } from "lucide-react-native";
import { useRef, useState } from "react";
import { Pressable, ScrollView, StyleSheet, View } from "react-native";
import { CATEGORY_ICON_COMPONENTS, CategoryToken } from "@/components/brand/category-token";
import { AppSheet } from "@/components/ui/app-sheet";
import { Button } from "@/components/ui/button";
import { SheetPrimaryButton } from "@/components/ui/sheet-primary-button";
import { InlineMessage } from "@/components/ui/inline-message";
import { Text } from "@/components/ui/text";
import { TextField } from "@/components/ui/text-field";
import { useTheme } from "@/hooks/use-theme";
import { Haptics } from "@/lib/haptics";
import { useCategoryActions } from "../hooks/use-category-actions";

export type EditorState = { mode: "create"; kind: CategoryKind } | { mode: "edit"; category: Category } | null;

/** Add or edit a category in a sheet: token preview, name, icon grid, colour dots; archive or restore when editing. */
export function CategoryEditor({ state, onClose }: { state: EditorState; onClose: () => void }) {
  return (
    <>{state ? <Body key={state.mode === "edit" ? state.category.id : state.kind} state={state} onClose={onClose} /> : null}</>
  );
}

function Body({ state, onClose }: { state: NonNullable<EditorState>; onClose: () => void }) {
  const { c } = useTheme();
  const editing = state.mode === "edit" ? state.category : null;
  const [name, setName] = useState(editing?.name ?? "");
  const [icon, setIcon] = useState<CategoryIcon>(editing?.icon ?? "tag");
  const [color, setColor] = useState<AccountColor>(editing?.color ?? "blue");
  const [error, setError] = useState<string>();
  const [formError, setFormError] = useState<string>();
  const id = useRef(newId());
  const { create, update } = useCategoryActions();
  const pending = create.isPending || update.isPending;

  async function save(input?: { archived: boolean }) {
    setFormError(undefined);
    try {
      if (input && editing) await update.mutateAsync({ id: editing.id, input });
      else if (editing) await update.mutateAsync({ id: editing.id, input: { name, icon, color } });
      else {
        const parsed = createCategorySchema.safeParse({ id: id.current, kind: state.mode === "create" ? state.kind : "expense", name, icon, color });
        if (!parsed.success) {
          Haptics.warn();
          return setError(parsed.error.issues[0]?.message);
        }
        await create.mutateAsync(parsed.data);
      }
      Haptics.success();
      onClose();
    } catch (e) {
      Haptics.warn();
      setFormError(e instanceof Error ? e.message : "Couldn't save. Try again.");
    }
  }

  return (
    <AppSheet
      open
      onClose={onClose}
      title={editing ? "Edit category" : "New category"}
      left={{ label: "Cancel", onPress: onClose }}
      footer={
        <View style={styles.actions}>
          <SheetPrimaryButton label={editing ? "Save changes" : "Add category"} busy={pending} onPress={() => void save()} />
        </View>
      }
    >
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <View style={styles.preview}>
          <CategoryToken category={{ icon, color }} size={64} />
        </View>
        <InlineMessage warn message={formError} />
        <TextField label="Name" value={name} maxLength={CATEGORY_NAME_MAX} autoFocus={!editing} onChangeText={(t) => { setName(t); setError(undefined); }} error={error} />
        <Text variant="subhead" tone="ink2">
          Icon
        </Text>
        <View accessibilityRole="radiogroup" style={styles.wrap}>
          {CATEGORY_ICONS.map((key) => {
            const Icon = CATEGORY_ICON_COMPONENTS[key];
            const on = key === icon;
            return (
              <Pressable key={key} accessibilityRole="radio" accessibilityLabel={key} accessibilityState={{ checked: on }} onPress={() => { Haptics.select(); setIcon(key); }} style={[styles.iconCell, { backgroundColor: on ? c.primary : c.card2 }]}>
                <Icon size={20} color={on ? c.onPrimary : c.ink2} />
              </Pressable>
            );
          })}
        </View>
        <Text variant="subhead" tone="ink2">
          Colour
        </Text>
        <View accessibilityRole="radiogroup" style={styles.wrap}>
          {ACCOUNT_SWATCHES.map((key) => (
            <Pressable key={key} accessibilityRole="radio" accessibilityLabel={key} accessibilityState={{ checked: key === color }} onPress={() => { Haptics.select(); setColor(key); }} style={[styles.swatch, { backgroundColor: rowColors[key] }]}>
              {key === color ? <Check size={18} color={fixed.white} strokeWidth={3} /> : null}
            </Pressable>
          ))}
        </View>
        {editing ? (
          <Button variant="text" label={editing.archivedAt ? "Restore category" : "Archive category"} onPress={() => void save({ archived: !editing.archivedAt })} />
        ) : null}
      </ScrollView>
    </AppSheet>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  header: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", paddingHorizontal: space.s, paddingTop: space.m },
  side: { width: 72 },
  content: { padding: space.gutter, gap: space.m },
  preview: { alignItems: "center", paddingVertical: space.s },
  wrap: { flexDirection: "row", flexWrap: "wrap", gap: space.s },
  iconCell: { width: 44, height: 44, borderRadius: 22, alignItems: "center", justifyContent: "center" },
  swatch: { width: 36, height: 36, borderRadius: 18, alignItems: "center", justifyContent: "center", margin: 4 },
  actions: { paddingHorizontal: space.gutter, paddingTop: 12 },
});
