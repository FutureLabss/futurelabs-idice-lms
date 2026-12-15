import { cn } from '@/lib/utils';

/** The app's logo (sidebar, mobile header, sign-in page). */
export function AppLogo({ className }: { className?: string }) {
  return (
    <img
      src="/futurelabs-logo.svg" // tenant-literal-ok: chosen app logo
      alt="FutureLabs" // tenant-literal-ok: chosen app logo
      className={cn('h-7 w-auto', className)}
    />
  );
}
