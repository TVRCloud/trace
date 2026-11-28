import { createContext } from "react";

/** A forced colour scheme for one part of the tree (the auth screens are always dark); null follows the system. */
export const SchemeContext = createContext<"light" | "dark" | null>(null);
