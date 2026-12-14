import { useMediaQuery } from "@/hooks/use-media-query";

/** From this width the opened transaction shows in a panel beside the list; narrower, in a dialog (a bottom sheet on a phone). */
export const usePanelRoom = () => useMediaQuery("(min-width: 64rem)");
