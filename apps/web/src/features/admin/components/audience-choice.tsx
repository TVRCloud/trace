import { useId } from "react";
import { type Audience, peopleText } from "../utils/announcement";
import { AudienceSegment } from "./audience-segment";

/** Who gets it, as two cards: Everyone (with the count, or why it can't be counted) or Chosen people. */
export function AudienceChoice({ value, onChange, everyone, everyoneFailed }: { value: Audience; onChange: (v: Audience) => void; everyone: number | null; everyoneFailed: boolean }) {
  const name = useId();
  const count = everyone !== null ? ` (${everyone.toLocaleString("en-IN")})` : everyoneFailed ? " (count unavailable)" : "";
  return (
    <fieldset className="grid gap-2">
      <legend className="sr-only">Who gets it</legend>
      <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
        <AudienceSegment name={name} value="all" current={value} onChange={onChange} title={`Everyone${count}`} hint={everyone !== null ? `${peopleText(everyone)} who haven't turned messages off` : "People who haven't turned messages off"} />
        <AudienceSegment name={name} value="users" current={value} onChange={onChange} title="Chosen people" hint="Pick them by name or email, up to 500" />
      </div>
    </fieldset>
  );
}
