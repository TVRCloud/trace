import { CheckUpdatesRow } from "@/features/app-update/components/check-updates-row";
import { ProfileScreen } from "@/features/profile/components/profile-screen";
import { PreferencesRow } from "@/features/settings/components/preferences-row";

export default function Profile() {
  return (
    <ProfileScreen
      rows={
        <>
          <PreferencesRow />
          <CheckUpdatesRow />
        </>
      }
    />
  );
}
