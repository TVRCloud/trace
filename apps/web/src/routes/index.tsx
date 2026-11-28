import { useQuery } from "@tanstack/react-query";
import { createFileRoute } from "@tanstack/react-router";
import { sessionQuery } from "@/features/auth/api/session-query";
import { LandingPage } from "@/features/landing/components/landing-page";

export const Route = createFileRoute("/")({
  component: function Landing() {
    // Non-blocking: the page renders at once; it switches to "Open Trace" when signed in.
    const { data: session } = useQuery(sessionQuery);
    return <LandingPage signedIn={!!session} />;
  },
});
