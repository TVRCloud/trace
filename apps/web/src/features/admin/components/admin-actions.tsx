import { type ReactNode, useContext } from "react";
import { createPortal } from "react-dom";
import { AdminActionsContext } from "../hooks/admin-actions-context";

/** A page's main action(s), shown in the header's top-right corner (the title lives in the layout, the action belongs to the page). */
export function AdminActions({ children }: { children: ReactNode }) {
  const slot = useContext(AdminActionsContext);
  return slot ? createPortal(children, slot) : null;
}
