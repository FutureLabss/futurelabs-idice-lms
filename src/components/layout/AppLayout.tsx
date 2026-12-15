import { Outlet } from 'react-router-dom';
import { useState } from 'react';
import { AppSidebar } from './AppSidebar';
import { NotificationBell } from './NotificationBell';
import { Button } from '@/components/ui/button';
import { Sheet, SheetContent, SheetTitle } from '@/components/ui/sheet';
import { Menu } from 'lucide-react';
import { AppLogo } from '@/components/shared/AppLogo';
import { PrivacyConsentGate } from '@/components/privacy/PrivacyConsentGate';
import { BeforeYouStartPrompt } from '@/components/intake/BeforeYouStartPrompt';


export function AppLayout() {
  const [mobileOpen, setMobileOpen] = useState(false);

  return (
    <div className="min-h-screen bg-background">
      {/* Desktop sidebar (fixed) */}
      <div className="hidden lg:block print:hidden">
        <AppSidebar />
      </div>

      {/* Mobile sidebar (drawer) */}
      <Sheet open={mobileOpen} onOpenChange={setMobileOpen}>
        <SheetContent side="left" className="p-0 w-72 bg-sidebar border-sidebar-border">
          <SheetTitle className="sr-only">Navigation</SheetTitle>
          <AppSidebar variant="mobile" onNavigate={() => setMobileOpen(false)} />
        </SheetContent>
      </Sheet>

      <main className="lg:ml-64 print:ml-0 min-h-screen">
        {/* Mobile top bar */}
        <header className="lg:hidden print:hidden sticky top-0 z-30 flex items-center gap-3 px-4 h-14 border-b border-border bg-background/95 backdrop-blur supports-[backdrop-filter]:bg-background/80">
          <Button
            variant="ghost"
            size="icon"
            className="h-9 w-9 -ml-2"
            onClick={() => setMobileOpen(true)}
            aria-label="Open menu"
          >
            <Menu className="h-5 w-5" />
          </Button>
          <AppLogo className="h-6" />
          <NotificationBell className="ml-auto" />
        </header>

        <div className="p-4 sm:p-6 lg:p-8 max-w-7xl">
          <BeforeYouStartPrompt />
          <Outlet />
        </div>
        <PrivacyConsentGate />
      </main>
    </div>
  );
}
