import { useMediaQuery } from "./use-media-query";

/** From this width a list has room for a panel beside it (the sidebar takes about 16 rem of it). */
export const useWide = () => useMediaQuery("(min-width: 80rem)");
