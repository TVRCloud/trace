import { CheckUpdatesRow } from "@/features/app-update/components/check-updates-row";
import { ProfileScreen } from "@/features/profile/components/profile-screen";

export default function Profile() {
  return <ProfileScreen rows={<CheckUpdatesRow />} />;
}
