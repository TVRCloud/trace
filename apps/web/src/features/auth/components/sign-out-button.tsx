import { LogOut } from "lucide-react";
import { Button } from "@/components/ui/button";
import { useSignOut } from "../hooks/use-sign-out";

export function SignOutButton() {
  const { signOut, pending } = useSignOut();
  return (
    <Button variant="ghost" onClick={signOut} disabled={pending}>
      <LogOut /> Sign out
    </Button>
  );
}
