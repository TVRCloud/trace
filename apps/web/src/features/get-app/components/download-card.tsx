import { Download, PackageX } from "lucide-react";
import { Button } from "@/components/ui/button";
import { QueryState } from "@/components/feedback/query-state";
import { Skeleton } from "@/components/ui/skeleton";
import { appReleaseQuery } from "../api/app-release-query";
import { formatSize } from "../utils/format-size";
import { CopyHash } from "./copy-hash";
import { useQuery } from "@tanstack/react-query";

const FRAME = "rounded-xl bg-card p-[clamp(1.25rem,3vw,2rem)] ring-1 ring-line2";

function DownloadSkeleton() {
  return (
    <section aria-busy="true" className={FRAME}>
      <span className="sr-only" role="status">
        Loading the latest version
      </span>
      <div aria-hidden="true" className="flex flex-col gap-3">
        <Skeleton className="h-4 w-[30%]" />
        <Skeleton className="h-6 w-[60%]" />
        <Skeleton className="h-11 w-[min(100%,20rem)]" />
      </div>
    </section>
  );
}

/** The current version, what is new, and the download button, from the public update endpoint. */
export function DownloadCard() {
  const query = useQuery(appReleaseQuery);
  return (
    <QueryState
      query={query}
      what="load the latest version"
      skeleton={<DownloadSkeleton />}
      isEmpty={(latest) => latest === null}
      empty={
        <section className={`${FRAME} flex items-start gap-3`}>
          <PackageX className="mt-0.5 size-5 shrink-0 text-ink2" aria-hidden="true" />
          <p className="text-body text-ink2">The Android app can't be downloaded right now. Try again in a few minutes.</p>
        </section>
      }
    >
      {(latest) =>
        latest ? (
          <section className={FRAME} aria-labelledby="download-title">
            <p className="text-footnote text-ink2">
              Version {latest.version}
              {formatSize(latest.size) ? `, ${formatSize(latest.size)}` : ""}
            </p>
            <h2 id="download-title" className="mt-1 text-title2 text-ink">
              {latest.headline || "The latest Trace for Android"}
            </h2>
            <div className="mt-5">
              <Button asChild size="lg">
                <a href={latest.url} download>
                  <Download aria-hidden="true" /> Download Trace for Android (APK)
                </a>
              </Button>
            </div>
            {latest.sha256 ? (
              <div className="mt-5">
                <CopyHash sha256={latest.sha256} />
              </div>
            ) : null}
          </section>
        ) : null
      }
    </QueryState>
  );
}
