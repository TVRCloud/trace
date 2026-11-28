import { UpdateBanner } from "@/features/app-update/components/update-banner";
import { OverviewScreen } from "@/features/overview/components/overview-screen";

export default function Overview() {
  return <OverviewScreen banner={<UpdateBanner />} />;
}
