import { useOnboarding } from "@/features/onboarding/onboarding-context";
import { OnboardingScreen } from "@/features/onboarding/onboarding-screen";

export default function Welcome() {
  const { finish } = useOnboarding();
  return <OnboardingScreen onFinish={finish} />;
}
