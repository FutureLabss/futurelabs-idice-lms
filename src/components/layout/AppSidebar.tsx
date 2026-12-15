import { NavLink } from 'react-router-dom';
import { useAuth } from '@/hooks/useAuth';
import { useHub } from '@/hubs/HubProvider';
import { hubUrl, rootUrl } from '@/hubs/resolveHub';
import { useMemo } from 'react';
import { untypedRpc } from '@/lib/untypedRpc';
import {
  LayoutDashboard,
  FileText,
  Users,
  GraduationCap,
  Building2,
  CreditCard,
  Bell,
  BarChart3,
  LogOut,
  FormInput,
  Shield,
  ShieldCheck,
  UserCircle,
  Wallet,
  Banknote,
  Receipt,
  PieChart,
  Mail,
  AlertTriangle,
  ClipboardCheck,
  Inbox,
  School,
  BookOpen,
  ChevronsUpDown,
  Check,
  Contact,
  Megaphone,
  CalendarClock,
  Activity,
  Award,
  UserMinus,
} from 'lucide-react';
import { cn } from '@/lib/utils';
import { Button } from '@/components/ui/button';
import { ThemeToggle } from '@/components/shared/ThemeToggle';
import { NotificationBell } from './NotificationBell';
import { useQuery } from '@tanstack/react-query';
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from '@/components/ui/dropdown-menu';


const adminNav = [
  { to: '/admin', icon: LayoutDashboard, label: 'Dashboard' },
  { to: '/admin/finance', icon: PieChart, label: 'Finance' },
  { to: '/admin/enrollments', icon: Users, label: 'Enrollments' },
  { to: '/admin/crm/leads', icon: Contact, label: 'Leads' },
  { to: '/admin/crm/campaigns', icon: Megaphone, label: 'Campaigns' },
  { to: '/admin/crm/follow-ups', icon: CalendarClock, label: 'Follow-ups' },
  { to: '/admin/crm/reports', icon: BarChart3, label: 'CRM Reports' },
  { to: '/admin/invoices', icon: FileText, label: 'Invoices' },
  { to: '/admin/payments', icon: CreditCard, label: 'Payments' },
  { to: '/admin/pending-payments', icon: Banknote, label: 'Pending Payments' },
  { to: '/admin/outstanding', icon: AlertTriangle, label: 'Outstanding' },
  { to: '/admin/other-income', icon: Wallet, label: 'Other Income' },
  { to: '/admin/expenses', icon: Receipt, label: 'Expenses' },
  { to: '/admin/programs', icon: GraduationCap, label: 'Programs' },
  { to: '/admin/classrooms', icon: School, label: 'Classrooms' },
  { to: '/admin/cohorts', icon: BookOpen, label: 'Cohorts' },
  { to: '/admin/certificates', icon: Award, label: 'Certificates' },
  { to: '/admin/dropouts', icon: UserMinus, label: 'Dropped off' },
  { to: '/admin/staff-invitations', icon: Mail, label: 'Staff Invitations' },
  { to: '/admin/organizations', icon: Building2, label: 'Organizations' },
  { to: '/admin/custom-fields', icon: FormInput, label: 'Custom Fields' },
  { to: '/admin/notifications', icon: Bell, label: 'Notifications' },
  { to: '/admin/bulk-email', icon: Mail, label: 'Bulk Email' },
  { to: '/admin/reports', icon: BarChart3, label: 'Reports' },
  { to: '/admin/audit-logs', icon: Shield, label: 'Audit Logs' },
];

const studentNav = [
  { to: '/student', icon: LayoutDashboard, label: 'My Dashboard' },
  { to: '/student/classrooms', icon: School, label: 'My Classrooms' },
  { to: '/student/notifications', icon: Bell, label: 'Notifications' },
  { to: '/student/invoices', icon: FileText, label: 'My Invoices' },
  { to: '/student/payments', icon: CreditCard, label: 'Payment History' },
];

const staffNav = [
  { to: '/staff/classrooms', icon: School, label: 'My Classrooms' },
  { to: '/notifications', icon: Bell, label: 'Notifications' },
  { to: '/staff/invitations', icon: Inbox, label: 'My Invitations' },
  { to: '/staff/invoices', icon: FileText, label: 'Invoice Company' },
];

const orgNav = [
  { to: '/org', icon: LayoutDashboard, label: 'Dashboard' },
  { to: '/org/enrollments', icon: Users, label: 'Sponsored Learners' },
  { to: '/org/reports', icon: BarChart3, label: 'Reports' },
];

const marketingNav = [
  { to: '/admin/crm/leads', icon: Contact, label: 'Leads' },
  { to: '/admin/crm/campaigns', icon: Megaphone, label: 'Campaigns' },
  { to: '/admin/crm/follow-ups', icon: CalendarClock, label: 'Follow-ups' },
  { to: '/admin/crm/reports', icon: BarChart3, label: 'CRM Reports' },
];

interface AppSidebarProps {
  variant?: 'desktop' | 'mobile';
  onNavigate?: () => void;
}

// Every hub the signed-in person can open; each opens on its own host.
function HubSwitcher() {
  const { hub, myHubs } = useHub();
  return (
    <div className="px-3 pb-2">
      <DropdownMenu>
        <DropdownMenuTrigger asChild>
          <button className="w-full flex items-center gap-2 px-3 py-2 rounded-lg text-xs font-medium bg-sidebar-accent/50 hover:bg-sidebar-accent transition-colors text-left">
            <Building2 className="h-3.5 w-3.5 text-sidebar-foreground/60 flex-shrink-0" />
            <span className="flex-1 truncate text-sidebar-foreground/80">{hub.name}</span>
            <ChevronsUpDown className="h-3 w-3 text-sidebar-foreground/40 flex-shrink-0" />
          </button>
        </DropdownMenuTrigger>
        <DropdownMenuContent side="right" align="end" className="w-52">
          <DropdownMenuLabel className="text-xs text-muted-foreground">Open another hub</DropdownMenuLabel>
          <DropdownMenuSeparator />
          {myHubs.map(h => (
            <DropdownMenuItem
              key={h.id}
              onClick={() => { if (h.id !== hub.id) window.location.assign(hubUrl(h.slug, '/')); }}
              className="flex items-center gap-2 cursor-pointer"
            >
              {h.id === hub.id ? <Check className="h-3.5 w-3.5 text-primary flex-shrink-0" /> : <span className="w-3.5" />}
              <span className="truncate">{h.name}</span>
            </DropdownMenuItem>
          ))}
          <DropdownMenuSeparator />
          <DropdownMenuItem onClick={() => window.location.assign(rootUrl('/hubs'))} className="cursor-pointer">
            All hubs
          </DropdownMenuItem>
        </DropdownMenuContent>
      </DropdownMenu>
    </div>
  );
}

export function AppSidebar({ variant = 'desktop', onNavigate }: AppSidebarProps) {
  const { signOut, user } = useAuth();
  const { hub, myHubs, settings, hasRole, isPlatformAdmin } = useHub();
  const isOwner = hasRole('owner');                 // old superadmin powers, in this hub
  const isAdmin = hasRole('owner', 'admin');
  const isMarketing = hasRole('marketing');
  const isOrganization = hasRole('sponsor');
  const isStaff = hasRole('staff') && !isAdmin;
  const brandName = settings.branding?.name || hub.name;
  const { data: canViewActivity = false } = useQuery({
    queryKey: ['can-view-activity-report', hub.id, user?.id],
    queryFn: async () => {
      const { data } = await untypedRpc('can_view_activity_report');
      return Boolean(data);
    },
    enabled: Boolean(user) && isAdmin,
    staleTime: 5 * 60_000,
  });
  const nav = useMemo(() => {
    const baseNav = isAdmin ? adminNav : isMarketing ? marketingNav : isOrganization ? orgNav : isStaff ? staffNav : studentNav;
    const adminExtras = isAdmin
      ? [
          ...(isOwner || canViewActivity ? [{ to: '/admin/activity', icon: Activity, label: 'Activity Report' }] : []),
          { to: '/admin/invoice-approvals', icon: ClipboardCheck, label: 'Invoice Approvals' },
          { to: '/admin/staff-invoices', icon: Inbox, label: isOwner ? 'Staff Invoices' : 'My Invoices' },
          ...(isOwner
            ? [
                { to: '/admin/payroll', icon: Banknote, label: 'Payroll' },
                { to: '/admin/manage-admins', icon: ShieldCheck, label: 'Manage Admins' },
              ]
            : []),
        ]
      : [];
    return [...baseNav, ...adminExtras];
  }, [isAdmin, isOrganization, isStaff, isMarketing, isOwner, canViewActivity]);

  const containerClass =
    variant === 'mobile'
      ? 'h-full w-full bg-sidebar text-sidebar-foreground flex flex-col'
      : 'fixed left-0 top-0 z-40 h-screen w-64 bg-sidebar text-sidebar-foreground flex flex-col border-r border-sidebar-border';

  const Wrapper: any = variant === 'mobile' ? 'div' : 'aside';

  return (
    <Wrapper className={containerClass}>
      <div className="px-6 py-6 border-b border-sidebar-border">
        <div className="flex items-center justify-between gap-2">
          <h1 className="font-heading text-xl font-bold tracking-tight truncate">{brandName}</h1>
          {variant === 'desktop' && <NotificationBell className="-mr-2 text-sidebar-foreground/70 hover:bg-sidebar-accent hover:text-sidebar-accent-foreground" />}
        </div>
        <p className="text-xs text-sidebar-foreground/60 mt-1">
          {isAdmin ? 'Admin Portal' : isOrganization ? 'Sponsor Portal' : isStaff ? 'Staff Portal' : 'Student Portal'}
        </p>
      </div>

      <nav className="flex-1 px-3 py-4 space-y-1 overflow-y-auto">
        {nav.map((item) => (
          <NavLink
            key={item.to}
            to={item.to}
            end={item.to === '/admin' || item.to === '/student' || item.to === '/org'}
            onClick={() => onNavigate?.()}
            className={({ isActive }) =>
              cn(
                'flex items-center gap-3 px-3 py-2.5 rounded-lg text-sm font-medium transition-all duration-200',
                isActive
                  ? 'bg-sidebar-primary text-sidebar-primary-foreground shadow-md'
                  : 'text-sidebar-foreground/70 hover:bg-sidebar-accent hover:text-sidebar-accent-foreground'
              )
            }
          >
            <item.icon className="h-4 w-4" />
            {item.label}
          </NavLink>
        ))}
      </nav>

      {(myHubs.length > 1 || isPlatformAdmin) && (
        <div className="border-t border-sidebar-border pt-2">
          <p className="px-6 py-1.5 text-[10px] font-semibold uppercase tracking-widest text-sidebar-foreground/40">Hub</p>
          <HubSwitcher />
          {isPlatformAdmin && (
            <a href={rootUrl('/platform/hubs')} className="mx-3 mb-2 flex items-center gap-2 px-3 py-2 rounded-lg text-xs font-medium text-sidebar-foreground/70 hover:bg-sidebar-accent">
              <Building2 className="h-3.5 w-3.5" /> Hub Management
            </a>
          )}
        </div>
      )}

      <div className="px-3 py-4 border-t border-sidebar-border">
        <div className="px-3 py-2 mb-2">
          <p className="text-xs text-sidebar-foreground/60 truncate">{user?.email}</p>
        </div>
        <div className="flex gap-1">
          <NavLink
            to="/profile"
            onClick={() => onNavigate?.()}
            className={({ isActive }) =>
              cn(
                'flex-1 flex items-center gap-2 px-3 py-2 rounded-lg text-sm font-medium transition-all',
                isActive ? 'bg-sidebar-primary text-sidebar-primary-foreground' : 'text-sidebar-foreground/70 hover:bg-sidebar-accent hover:text-sidebar-accent-foreground'
              )
            }
          >
            <UserCircle className="h-4 w-4" /> Profile
          </NavLink>
          <ThemeToggle />
        </div>
        <Button
          variant="ghost"
          className="w-full justify-start gap-3 mt-1 text-sidebar-foreground/70 hover:text-sidebar-foreground hover:bg-sidebar-accent"
          onClick={() => { onNavigate?.(); signOut(); }}
        >
          <LogOut className="h-4 w-4" />
          Sign Out
        </Button>
      </div>
    </Wrapper>
  );
}
