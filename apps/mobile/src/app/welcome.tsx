import { useLaunch } from "@/features/launch/launch-context";
import { OnboardingScreen } from "@/features/onboarding/components/onboarding-screen";

export default function Welcome() {
  const { finishTour } = useLaunch();
  return <OnboardingScreen onFinish={finishTour} />;
}
