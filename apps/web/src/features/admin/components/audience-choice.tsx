import { useId } from "react";
import { type Audience, peopleText } from "../utils/announcement";
import { AudienceSegment as Segment } from "./audience-segment";

/** Audience as a segmented control: Everyone (N) or Chosen people. The count comes from the server, or says why it can't. Real radios underneath, so arrows work. */
export function AudienceChoice({ value, onChange, everyone, everyoneFailed }: { value: Audience; onChange: (v: Audience) => void; everyone: number | null; everyoneFailed: boolean }) {
  const name = useId();
  const count = everyone !== null ? ` (${everyone.toLocaleString("en-IN")})` : everyoneFailed ? " (count unavailable)" : "";
  return (
    <fieldset className="grid gap-2">
      <legend className="mb-1 text-subhead">Who gets it</legend>
      <div className="flex gap-1 rounded-full bg-card2 p-1">
        <Segment name={name} value="all" current={value} onChange={onChange}>
          Everyone{count}
        </Segment>
        <Segment name={name} value="users" current={value} onChange={onChange}>
          Chosen people
        </Segment>
      </div>
      <p className="text-caption text-ink2">
        {value === "all"
          ? everyone !== null
            ? `${peopleText(everyone)} who haven't turned messages from Trace off.`
            : "People who haven't turned messages from Trace off."
          : "Search by name or email. Up to 500 at once."}
      </p>
    </fieldset>
  );
}
