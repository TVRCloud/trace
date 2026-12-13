import { useMediaQuery } from "@/hooks/use-media-query"
import { useTheme } from "@/hooks/use-theme"
import { Toaster as Sonner, type ToasterProps } from "sonner"
import { CircleCheckIcon, InfoIcon, TriangleAlertIcon, OctagonXIcon, Loader2Icon } from "lucide-react"

const Toaster = ({ ...props }: ToasterProps) => {
  const { resolved } = useTheme()
  // Bottom right (states.md). Below lg the floating tab bar sits at the bottom, so toasts lift above it.
  const barVisible = !useMediaQuery("(min-width: 64rem)")
  const bottom = barVisible ? "calc(5.5rem + env(safe-area-inset-bottom))" : "1.5rem"

  return (
    <Sonner
      theme={resolved}
      position="bottom-right"
      offset={{ bottom, right: "1.5rem" }}
      mobileOffset={{ bottom, left: "1rem", right: "1rem" }}
      className="toaster group"
      icons={{
        success: (
          <CircleCheckIcon className="size-4" />
        ),
        info: (
          <InfoIcon className="size-4" />
        ),
        warning: (
          <TriangleAlertIcon className="size-4" />
        ),
        error: (
          <OctagonXIcon className="size-4" />
        ),
        loading: (
          <Loader2Icon className="size-4 animate-spin" />
        ),
      }}
      style={
        {
          // Toasts have their own tokens (never derived from ink/bg, design rule 9).
          "--normal-bg": "var(--t-toast)",
          "--normal-text": "var(--t-on-toast)",
          "--normal-border": "transparent",
          "--border-radius": "var(--t-radius-md)",
        } as React.CSSProperties
      }
      toastOptions={{
        classNames: {
          toast: "cn-toast",
        },
      }}
      {...props}
    />
  )
}

export { Toaster }
