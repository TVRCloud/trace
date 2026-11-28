import { createContext, useContext } from "react";

/** Lets the tour tell the root layout it's done (the layout owns the guard). */
export const OnboardingContext = createContext<{ finish: () => void }>({ finish: () => {} });
export const useOnboarding = () => useContext(OnboardingContext);
