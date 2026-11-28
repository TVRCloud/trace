import { Eye, EyeOff } from "lucide-react";
import { InputGroupButton } from "@/components/ui/input-group";

/** Show/hide for a password input group (44 px target; warns that the password will be visible). */
export function PasswordToggle({ visible, onToggle }: { visible: boolean; onToggle: () => void }) {
  return (
    <InputGroupButton
      size="icon-sm"
      className="size-11 rounded-full text-ink2 hover:bg-card hover:text-ink"
      aria-label={visible ? "Hide password" : "Show password (it will be visible on screen)"}
      aria-pressed={visible}
      onClick={onToggle}
    >
      {visible ? <EyeOff className="size-5" /> : <Eye className="size-5" />}
    </InputGroupButton>
  );
}
