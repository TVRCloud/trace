import { useQuery } from "@tanstack/react-query";
import { type CategoryKind, pickable } from "@trace/shared/categories";
import { radii, space } from "@trace/ui-tokens";
import { ChevronRight, Plus } from "lucide-react-native";
import { Fragment, useState } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { CategoryToken } from "@/components/brand/category-token";
import { LargeTitleScreen } from "@/components/layout/large-title-screen";
import { RoundIconButton } from "@/components/navigation/bar-buttons";
import { Button } from "@/components/ui/button";
import { InlineMessage } from "@/components/ui/inline-message";
import { SegmentedControl } from "@/components/ui/segmented-control";
import { Squircle } from "@/components/ui/squircle";
import { Text } from "@/components/ui/text";
import { useTheme } from "@/hooks/use-theme";
import { categoriesQuery } from "@/lib/categories";
import { CategoryEditor, type EditorState } from "./category-editor";

/** Categories (pushed from Profile): Spending and Income lists, add, edit, archive and restore. */
export function CategoriesScreen() {
  const { c } = useTheme();
  const query = useQuery(categoriesQuery);
  const [kind, setKind] = useState<CategoryKind>("expense");
  const [editor, setEditor] = useState<EditorState>(null);
  const all = query.data ?? [];
  const live = pickable(all, kind);
  const archived = all.filter((x) => x.kind === kind && x.archivedAt !== null);

  const list = (items: typeof all) => (
    <Squircle radius={radii.lg} fill={c.card} style={styles.card}>
      {items.map((cat, i) => (
        <Fragment key={cat.id}>
          {i > 0 ? <View style={[styles.hairline, { backgroundColor: c.line2 }]} /> : null}
          <Pressable accessibilityRole="button" onPress={() => setEditor({ mode: "edit", category: cat })} style={({ pressed }) => [styles.row, pressed && { backgroundColor: c.card2 }]}>
            <CategoryToken category={cat} size={36} />
            <Text variant="body" style={styles.flex}>
              {cat.name}
            </Text>
            <ChevronRight size={18} color={c.ink3} />
          </Pressable>
        </Fragment>
      ))}
    </Squircle>
  );

  return (
    <LargeTitleScreen
      title="Categories"
      back
      showAlerts={false}
      actions={<RoundIconButton icon={Plus} label="Add category" onPress={() => setEditor({ mode: "create", kind })} />}
      onRefresh={() => void query.refetch()}
      refreshing={query.isRefetching}
    >
      <View style={styles.stack}>
        <SegmentedControl
          options={[
            { value: "expense", label: "Spending" },
            { value: "income", label: "Income" },
          ]}
          value={kind}
          onChange={setKind}
        />
        {query.isPending ? (
          <Squircle radius={radii.lg} fill={c.card} style={{ height: 360 }} />
        ) : query.isError ? (
          <>
            <InlineMessage warn message="Your categories didn't load. Check your connection and try again." />
            <Button variant="secondary" label="Try again" onPress={() => void query.refetch()} />
          </>
        ) : (
          <>
            {list(live)}
            {archived.length ? (
              <>
                <Text variant="headline">Archived</Text>
                {list(archived)}
              </>
            ) : null}
          </>
        )}
      </View>
      <CategoryEditor state={editor} onClose={() => setEditor(null)} />
    </LargeTitleScreen>
  );
}

const styles = StyleSheet.create({
  stack: { gap: space.l },
  card: { paddingVertical: space.xs },
  row: { flexDirection: "row", alignItems: "center", gap: space.m, minHeight: 56, paddingHorizontal: space.gutter },
  hairline: { height: StyleSheet.hairlineWidth, marginLeft: space.gutter + 36 + space.m },
  flex: { flex: 1 },
});
