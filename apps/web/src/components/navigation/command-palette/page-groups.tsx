import { useNavigate } from "@tanstack/react-router";
import { Settings, Tags } from "lucide-react";
import { useShell } from "@/components/layout/shell-context";
import { SETTINGS_SECTIONS, matchesQuery } from "@/utils/palette-search";
import { navGroups } from "../nav-items";
import { PaletteGroup, PaletteItem } from "./palette-item";

/** Every page (the sidebar's own list, so Admin pages only for an admin with the permission). */
export function PageGroups({ text, run }: { text: string; run: (action: () => void) => () => void }) {
  const { adminPermissions, isAdmin } = useShell();
  const navigate = useNavigate();
  return (
    <>
      {navGroups(isAdmin, adminPermissions).map((group) => {
        const items = group.items.filter((i) => i.to !== "/settings" && matchesQuery(text, i.label, i.description, group.label));
        return items.length === 0 ? null : (
          <PaletteGroup key={group.id} heading={group.label}>
            {items.map((item) => (
              <PaletteItem key={item.label} id={`page:${item.to}${item.hash ? `#${item.hash}` : ""}`} icon={<item.icon />} label={item.label} hint={item.description} onSelect={run(() => void navigate({ to: item.to, hash: item.hash }))} />
            ))}
          </PaletteGroup>
        );
      })}
    </>
  );
}

/** Settings and one row per section of it. */
export function SettingsGroup({ text, run }: { text: string; run: (action: () => void) => () => void }) {
  const navigate = useNavigate();
  const showSettings = matchesQuery(text, "Settings", "Profile, money, notifications");
  const showCategories = matchesQuery(text, "Categories", "Add, rename, recolour or archive", "manage");
  const sections = SETTINGS_SECTIONS.filter((s) => matchesQuery(text, s.label, s.hint, "settings", ...s.keywords));
  if (!showSettings && !showCategories && sections.length === 0) return null;
  return (
    <PaletteGroup heading="Settings">
      {showSettings ? <PaletteItem id="settings:page" icon={<Settings />} label="Settings" hint="Profile, money, notifications" onSelect={run(() => void navigate({ to: "/settings" }))} /> : null}
      {showCategories ? <PaletteItem id="settings:categories" icon={<Tags />} label="Categories" hint="Add, rename, recolour or archive" onSelect={run(() => void navigate({ to: "/categories" }))} /> : null}
      {sections.map((s) => (
        <PaletteItem key={s.id} id={`settings:${s.id}`} icon={<Settings />} label={s.label} hint={s.hint} onSelect={run(() => void navigate({ to: "/settings", hash: s.id }))} />
      ))}
    </PaletteGroup>
  );
}
