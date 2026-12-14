import { Link, type LinkProps } from "@tanstack/react-router";
import { ChevronRight, type LucideIcon } from "lucide-react";
import { LINK_ROW } from "../utils/settings-styles";

/** A settings row that opens another page: icon, title, one line of what is there, a chevron. `search` is the target route's own search. */
export function LinkRow({ icon: Icon, title, body, to, search }: { icon: LucideIcon; title: string; body: string } & Pick<LinkProps, "to" | "search">) {
  return (
    <Link to={to} search={search} className={LINK_ROW}>
      <Icon className="size-5 shrink-0 text-ink2" aria-hidden="true" />
      <span className="min-w-0 flex-1">
        <span className="block text-subhead font-semibold">{title}</span>
        <span className="block text-footnote text-ink2">{body}</span>
      </span>
      <ChevronRight className="size-5 shrink-0 text-ink3" aria-hidden="true" />
    </Link>
  );
}
