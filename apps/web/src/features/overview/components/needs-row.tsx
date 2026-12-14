import type { LinkProps } from "@tanstack/react-router";
import type { LucideIcon } from "lucide-react";
import { ListRow } from "@/components/layout/list-row";
import { RowIcon } from "@/components/layout/row-icon";

/** One row of "Needs you": a toned icon tile, what needs doing, and a line of detail. The whole row is the link. */
export function NeedsRow({ icon, tone, title, detail, ...link }: { icon: LucideIcon; tone: "ember" | "sea" | "neutral"; title: string; detail: string } & Pick<LinkProps, "to" | "search">) {
  return <ListRow {...link} leading={<RowIcon icon={icon} tone={tone} />} title={title} subtitle={detail} />;
}
