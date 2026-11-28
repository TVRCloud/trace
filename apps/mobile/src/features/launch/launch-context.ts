import { createContext, useContext } from "react";

/** Lets the welcome tour tell the root layout it's done (the layout owns the route guards). */
export const LaunchContext = createContext<{ finishTour: () => void }>({ finishTour: () => {} });

export const useLaunch = () => useContext(LaunchContext);
