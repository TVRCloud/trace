import { createContext } from "react";

/** The element in the page header where a page puts its main action (top right). Null until the header has mounted. */
export const AdminActionsContext = createContext<HTMLElement | null>(null);
