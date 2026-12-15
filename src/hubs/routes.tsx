// Routes for subdomain tenancy. AppRoutes picks RootRoutes or HubRoutes from the
// host (resolveHub). On a hub host, links are plain paths (/admin, /student/...);
// moving to another hub or the root domain is window.location.assign(hubUrl|rootUrl).
// There is never a /:hubSlug path prefix.
import { lazy, Suspense, useEffect, useState, type ReactNode } from 'react';
import { Navigate, Outlet, Route, Routes, useLocation, useParams } from 'react-router-dom';
import { AppLayout } from '@/components/layout/AppLayout';
import { PlatformLayout } from '@/components/layout/PlatformLayout';
import { useAuth } from '@/hooks/useAuth';
import { supabase } from '@/lib/supabase';
import { HubProvider, useHub, type HubRole } from '@/hubs/HubProvider';
import { hubUrl, resolveHub, rootUrl } from '@/hubs/resolveHub';
import { usePublicHub } from '@/hubs/usePublicHub';
import { activeFormat, setActiveFormat } from '@/lib/hubFormat';

// --- public / root pages ------------------------------------------------------
const LoginPage = lazy(() => import('@/pages/auth/LoginPage'));
const ResetPasswordPage = lazy(() => import('@/pages/auth/ResetPasswordPage'));
const SetPasswordPage = lazy(() => import('@/pages/auth/SetPasswordPage'));
const RootLandingPage = lazy(() => import('@/pages/root/RootLandingPage'));
const HubPickerPage = lazy(() => import('@/pages/root/HubPickerPage'));
const ReconnectPage = lazy(() => import('@/pages/public/ReconnectPage'));
const CertificatePage = lazy(() => import('@/pages/public/CertificatePage'));
const EnrollPage = lazy(() => import('@/pages/public/EnrollPage'));
const StudentSignupPage = lazy(() => import('@/pages/public/StudentSignupPage'));
const AcceptInvitationPage = lazy(() => import('@/pages/public/AcceptInvitationPage'));
const AcceptHubInvitationPage = lazy(() => import('@/pages/public/AcceptHubInvitationPage'));
const NotFound = lazy(() => import('@/pages/NotFound'));

// --- platform admin (root domain) --------------------------------------------
const HubsPage = lazy(() => import('@/pages/admin/HubsPage'));
const PlatformJobsPage = lazy(() => import('@/pages/platform/PlatformJobsPage'));
const PlatformAdminsPage = lazy(() => import('@/pages/platform/PlatformAdminsPage'));
const PlatformAuditPage = lazy(() => import('@/pages/platform/PlatformAuditPage'));

// --- hub pages ----------------------------------------------------------------
const DropoutsPage = lazy(() => import('@/pages/admin/DropoutsPage'));
const CertificatesPage = lazy(() => import('@/pages/admin/CertificatesPage'));
const AdminDashboard = lazy(() => import('@/pages/admin/AdminDashboard'));
const EnrollmentsPage = lazy(() => import('@/pages/admin/EnrollmentsPage'));
const EnrollmentDetailPage = lazy(() => import('@/pages/admin/EnrollmentDetailPage'));
const InvoicesPage = lazy(() => import('@/pages/admin/InvoicesPage'));
const InvoiceDetailPage = lazy(() => import('@/pages/admin/InvoiceDetailPage'));
const CreateInvoicePage = lazy(() => import('@/pages/admin/CreateInvoicePage'));
const EditInvoicePage = lazy(() => import('@/pages/admin/EditInvoicePage'));
const PaymentsPage = lazy(() => import('@/pages/admin/PaymentsPage'));
const PendingPaymentsPage = lazy(() => import('@/pages/admin/PendingPaymentsPage'));
const ProgramsPage = lazy(() => import('@/pages/admin/ProgramsPage'));
const ProgramDetailPage = lazy(() => import('@/pages/admin/ProgramDetailPage'));
const OrganizationsPage = lazy(() => import('@/pages/admin/OrganizationsPage'));
const CustomFieldsPage = lazy(() => import('@/pages/admin/CustomFieldsPage'));
const NotificationsPage = lazy(() => import('@/pages/admin/NotificationsPage'));
const ReportsPage = lazy(() => import('@/pages/admin/ReportsPage'));
const PartnerReportPage = lazy(() => import('@/pages/admin/PartnerReportPage'));
const AuditLogPage = lazy(() => import('@/pages/admin/AuditLogPage'));
const ActivityReportPage = lazy(() => import('@/pages/admin/ActivityReportPage'));
const ManageAdminsPage = lazy(() => import('@/pages/admin/ManageAdminsPage'));
const PayrollPage = lazy(() => import('@/pages/admin/PayrollPage'));
const OtherIncomePage = lazy(() => import('@/pages/admin/OtherIncomePage'));
const ExpensesPage = lazy(() => import('@/pages/admin/ExpensesPage'));
const FinanceDashboardPage = lazy(() => import('@/pages/admin/FinanceDashboardPage'));
const BulkEmailPage = lazy(() => import('@/pages/admin/BulkEmailPage'));
const OutstandingInvoicesPage = lazy(() => import('@/pages/admin/OutstandingInvoicesPage'));
const InvoiceApprovalsPage = lazy(() => import('@/pages/admin/InvoiceApprovalsPage'));
const StaffInvoicesAdminPage = lazy(() => import('@/pages/admin/StaffInvoicesAdminPage'));
const ClassroomsPage = lazy(() => import('@/pages/admin/ClassroomsPage'));
const ClassroomDetailPage = lazy(() => import('@/pages/admin/ClassroomDetailPage'));
const CohortsPage = lazy(() => import('@/pages/admin/CohortsPage'));
const CohortDetailPage = lazy(() => import('@/pages/admin/CohortDetailPage'));
const StaffInvitationsAdminPage = lazy(() => import('@/pages/admin/StaffInvitationsAdminPage'));
const CrmLeadsPage = lazy(() => import('@/pages/admin/CrmLeadsPage'));
const CrmLeadDetailPage = lazy(() => import('@/pages/admin/CrmLeadDetailPage'));
const CrmCampaignsPage = lazy(() => import('@/pages/admin/CrmCampaignsPage'));
const CrmFollowUpsPage = lazy(() => import('@/pages/admin/CrmFollowUpsPage'));
const CrmReportsPage = lazy(() => import('@/pages/admin/CrmReportsPage'));
const StaffInvoicesPage = lazy(() => import('@/pages/staff/StaffInvoicesPage'));
const StaffClassroomsPage = lazy(() => import('@/pages/staff/StaffClassroomsPage'));
const ClassroomWorkspacePage = lazy(() => import('@/pages/staff/ClassroomWorkspacePage'));
const StaffInvitationsPage = lazy(() => import('@/pages/staff/StaffInvitationsPage'));
const StudentDashboard = lazy(() => import('@/pages/student/StudentDashboard'));
const StudentInvoicesPage = lazy(() => import('@/pages/student/StudentInvoicesPage'));
const StudentInvoiceDetailPage = lazy(() => import('@/pages/student/StudentInvoiceDetailPage'));
const PaymentCallbackPage = lazy(() => import('@/pages/student/PaymentCallbackPage'));
const StudentPaymentsPage = lazy(() => import('@/pages/student/StudentPaymentsPage'));
const StudentNotificationsPage = lazy(() => import('@/pages/student/StudentNotificationsPage'));
const StudentClassroomsPage = lazy(() => import('@/pages/student/StudentClassroomsPage'));
const StudentClassroomPage = lazy(() => import('@/pages/student/StudentClassroomPage'));
const OrgDashboard = lazy(() => import('@/pages/org/OrgDashboard'));
const OrgEnrollmentsPage = lazy(() => import('@/pages/org/OrgEnrollmentsPage'));
const OrgReportsPage = lazy(() => import('@/pages/org/OrgReportsPage'));
const ProfilePage = lazy(() => import('@/pages/profile/ProfilePage'));
const AssignmentDetailPage = lazy(() => import('@/pages/shared/AssignmentDetailPage'));
const PresentationDetailPage = lazy(() => import('@/pages/shared/PresentationDetailPage'));

export const PageSpinner = () => (
  <div className="flex items-center justify-center min-h-screen">
    <div className="animate-spin rounded-full h-8 w-8 border-b-2 border-primary" />
  </div>
);

export function AppRoutes() {
  const host = resolveHub();
  if (host.kind === 'hub') return <HubFormatFromHost><HubRoutes /></HubFormatFromHost>;
  if (host.kind === 'root') return <RootRoutes />;
  return <UnknownHost />;
}

// Public pages on a hub host (enrol, certificate, reconnect…) format money and
// dates in that hub's currency/locale before anyone signs in; HubProvider then
// replaces this with the full settings.
function HubFormatFromHost({ children }: { children: ReactNode }) {
  const { hub, loading } = usePublicHub();
  if (loading) return <PageSpinner />;
  if (hub && !activeFormat()) setActiveFormat(hub);
  return <>{children}</>;
}

function UnknownHost() {
  useEffect(() => { window.location.assign(rootUrl('/')); }, []);
  return <PageSpinner />;
}

// =============================================================================
// Root domain: landing, /login, /hubs, /platform/*, old-URL redirect
// =============================================================================
function RootRoutes() {
  return (
    <Suspense fallback={<PageSpinner />}>
      <Routes>
        <Route path="/" element={<RootLandingPage />} />
        <Route path="/login" element={<LoginPage />} />
        <Route path="/reset-password" element={<ResetPasswordPage />} />
        <Route path="/set-password" element={<SetPasswordPage />} />
        <Route path="/hubs" element={<HubPickerPage />} />
        <Route path="/platform" element={<RequirePlatformAdmin />}>
          <Route element={<PlatformLayout />}>
            <Route index element={<Navigate to="hubs" replace />} />
            <Route path="hubs" element={<HubsPage />} />
            <Route path="jobs" element={<PlatformJobsPage />} />
            <Route path="admins" element={<PlatformAdminsPage />} />
            <Route path="audit" element={<PlatformAuditPage />} />
          </Route>
        </Route>
        {/* links printed or emailed before hub hosts existed; each resolves its hub from the code/token */}
        <Route path="/certificate/:code" element={<CertificatePage />} />
        <Route path="/reconnect/:token" element={<ReconnectPage />} />
        <Route path="/accept-invitation" element={<AcceptInvitationPage />} />
        <Route path="/accept-hub-invitation" element={<AcceptHubInvitationPage />} />
        <Route path="*" element={<LegacyRedirect />} />
      </Routes>
    </Suspense>
  );
}

function RequirePlatformAdmin() {
  const { user, loading } = useAuth();
  const [ok, setOk] = useState<boolean | null>(null);
  useEffect(() => {
    if (!user) return;
    supabase.rpc('is_platform_admin').then(({ data }) => setOk(!!data));
  }, [user]);
  if (loading) return <PageSpinner />;
  if (!user) return <Navigate to="/login?next=/platform" replace />;
  if (ok === null) return <PageSpinner />;
  return ok ? <Outlet /> : <Navigate to="/hubs" replace />;
}

// Old bookmarks (/admin/finance, /student/...) on the root domain: the person's
// only hub, else the hub picker. Signed out: sign in first, then come back here.
function LegacyRedirect() {
  const { user, loading } = useAuth();
  const location = useLocation();
  const path = location.pathname + location.search;

  useEffect(() => {
    if (loading || !user) return;
    Promise.all([supabase.rpc('get_my_hubs'), supabase.rpc('is_platform_admin')]).then(([h, p]) => {
      const hubs = (h.data as Array<{ slug: string }> | null) ?? [];
      if (hubs.length === 1 && !p.data) window.location.assign(hubUrl(hubs[0].slug, path));
      else window.location.assign(rootUrl('/hubs'));
    });
  }, [loading, user, path]);

  if (loading) return <PageSpinner />;
  if (!user) return <Navigate to={`/login?next=${encodeURIComponent(path)}`} replace />;
  return <PageSpinner />;
}

// =============================================================================
// Hub host: public pages resolve the hub on the server (get_public_hub(slug) or
// the token); everything else is inside <HubProvider>.
// =============================================================================
function HubRoutes() {
  return (
    <Suspense fallback={<PageSpinner />}>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="/enroll" element={<EnrollPage />} />
        <Route path="/certificate/:code" element={<CertificatePage />} />
        <Route path="/reconnect/:token" element={<ReconnectPage />} />
        <Route path="/students/:id" element={<StudentSignupPage />} />
        <Route path="/enroll/complete/:id" element={<LegacyEnrollRedirect />} />
        <Route path="/accept-invitation" element={<AcceptInvitationPage />} />
        <Route path="/accept-hub-invitation" element={<AcceptHubInvitationPage />} />
        <Route path="/reset-password" element={<ResetPasswordPage />} />
        <Route path="/set-password" element={<SetPasswordPage />} />
        <Route path="/*" element={<HubApp />} />
      </Routes>
    </Suspense>
  );
}

function LegacyEnrollRedirect() {
  const { id } = useParams();
  return <Navigate to={`/students/${id}`} replace />;
}

/** Where each role lands on a hub host */
function roleHome(hasRole: (...r: HubRole[]) => boolean): string {
  if (hasRole('owner', 'admin')) return '/admin';
  if (hasRole('manager')) return '/admin/classrooms';
  if (hasRole('sponsor')) return '/org';
  if (hasRole('staff')) return '/staff/classrooms';
  if (hasRole('marketing')) return '/admin/crm/leads';
  return '/student';
}

function RoleRedirect() {
  const { hasRole } = useHub();
  return <Navigate to={roleHome(hasRole)} replace />;
}

// Admin section: owners/admins everywhere; training managers on the classroom,
// cohort, certificate and dropout pages (their documented duties); marketing on CRM.
const MANAGER_PATHS = ['/admin/classrooms', '/admin/cohorts', '/admin/certificates', '/admin/dropouts',
                       '/admin/assignments', '/admin/presentations'];
function AdminGuard() {
  const { hasRole } = useHub();
  const { pathname } = useLocation();
  if (hasRole('owner', 'admin')) return <Outlet />;
  if (hasRole('manager') && MANAGER_PATHS.some((p) => pathname.startsWith(p))) return <Outlet />;
  if (hasRole('marketing') && pathname.startsWith('/admin/crm')) return <Outlet />;
  return <Navigate to={roleHome(hasRole)} replace />;
}

function PrefetchChunks() {
  const { hasRole } = useHub();
  useEffect(() => {
    // vite.config groups pages by section into shared chunks, so one import()
    // per section downloads the entire section.
    const preload = () => {
      if (hasRole('owner', 'admin', 'marketing', 'manager')) import('@/pages/admin/AdminDashboard');
      else if (hasRole('staff')) import('@/pages/staff/StaffClassroomsPage');
      else if (hasRole('sponsor')) import('@/pages/org/OrgDashboard');
      else import('@/pages/student/StudentDashboard');
      import('@/pages/profile/ProfilePage');
    };
    if ('requestIdleCallback' in window) {
      const id = requestIdleCallback(preload, { timeout: 3000 });
      return () => cancelIdleCallback(id);
    }
    const id = setTimeout(preload, 200);
    return () => clearTimeout(id);
  }, [hasRole]);
  return null;
}

// Signed-out visitors are sent to sign in only for paths the app has; anything
// else is a plain 404 rather than a login prompt.
const APP_SECTIONS = ['/admin', '/staff', '/student', '/org', '/profile', '/notifications'];

function HubApp() {
  const { user, loading } = useAuth();
  const { pathname } = useLocation();
  const known = pathname === '/' || APP_SECTIONS.some((p) => pathname === p || pathname.startsWith(`${p}/`));
  if (!loading && !user && !known) return <Suspense fallback={<PageSpinner />}><NotFound /></Suspense>;
  return <HubProvider><HubAppRoutes /></HubProvider>;
}

function HubAppRoutes() {
  return (
    <>
      <PrefetchChunks />
      <Suspense fallback={<PageSpinner />}>
        <Routes>
          <Route path="/" element={<RoleRedirect />} />
          <Route element={<AppLayout />}>
            <Route element={<AdminGuard />}>
              <Route path="/admin" element={<AdminDashboard />} />
              <Route path="/admin/enrollments" element={<EnrollmentsPage />} />
              <Route path="/admin/enrollments/:id" element={<EnrollmentDetailPage />} />
              <Route path="/admin/invoices" element={<InvoicesPage />} />
              <Route path="/admin/invoices/:id" element={<InvoiceDetailPage />} />
              <Route path="/admin/invoices/:id/edit" element={<EditInvoicePage />} />
              <Route path="/admin/invoices/new" element={<CreateInvoicePage />} />
              <Route path="/admin/bulk-email" element={<BulkEmailPage />} />
              <Route path="/admin/crm/leads" element={<CrmLeadsPage />} />
              <Route path="/admin/crm/leads/:id" element={<CrmLeadDetailPage />} />
              <Route path="/admin/crm/campaigns" element={<CrmCampaignsPage />} />
              <Route path="/admin/crm/follow-ups" element={<CrmFollowUpsPage />} />
              <Route path="/admin/crm/reports" element={<CrmReportsPage />} />
              <Route path="/admin/payments" element={<PaymentsPage />} />
              <Route path="/admin/pending-payments" element={<PendingPaymentsPage />} />
              <Route path="/admin/programs" element={<ProgramsPage />} />
              <Route path="/admin/programs/:id" element={<ProgramDetailPage />} />
              <Route path="/admin/organizations" element={<OrganizationsPage />} />
              <Route path="/admin/custom-fields" element={<CustomFieldsPage />} />
              <Route path="/admin/notifications" element={<NotificationsPage />} />
              <Route path="/admin/reports" element={<ReportsPage />} />
              <Route path="/admin/reports/pind" element={<PartnerReportPage />} />
              <Route path="/admin/audit-logs" element={<AuditLogPage />} />
              <Route path="/admin/activity" element={<ActivityReportPage />} />
              <Route path="/admin/manage-admins" element={<ManageAdminsPage />} />
              <Route path="/admin/payroll" element={<PayrollPage />} />
              <Route path="/admin/other-income" element={<OtherIncomePage />} />
              <Route path="/admin/expenses" element={<ExpensesPage />} />
              <Route path="/admin/finance" element={<FinanceDashboardPage />} />
              <Route path="/admin/outstanding" element={<OutstandingInvoicesPage />} />
              <Route path="/admin/invoice-approvals" element={<InvoiceApprovalsPage />} />
              <Route path="/admin/staff-invoices" element={<StaffInvoicesAdminPage />} />
              <Route path="/admin/classrooms" element={<ClassroomsPage />} />
              <Route path="/admin/classrooms/:id" element={<ClassroomDetailPage />} />
              <Route path="/admin/assignments/:id" element={<AssignmentDetailPage />} />
              <Route path="/admin/presentations/:id" element={<PresentationDetailPage />} />
              <Route path="/admin/cohorts" element={<CohortsPage />} />
              <Route path="/admin/cohorts/:id" element={<CohortDetailPage />} />
              <Route path="/admin/certificates" element={<CertificatesPage />} />
              <Route path="/admin/dropouts" element={<DropoutsPage />} />
              <Route path="/admin/staff-invitations" element={<StaffInvitationsAdminPage />} />
            </Route>

            {/* Staff */}
            <Route path="/staff/invoices" element={<StaffInvoicesPage />} />
            <Route path="/staff/classrooms" element={<StaffClassroomsPage />} />
            <Route path="/staff/classrooms/:id" element={<ClassroomWorkspacePage />} />
            <Route path="/staff/assignments/:id" element={<AssignmentDetailPage />} />
            <Route path="/staff/presentations/:id" element={<PresentationDetailPage />} />
            <Route path="/staff/invitations" element={<StaffInvitationsPage />} />

            {/* Student */}
            <Route path="/student" element={<StudentDashboard />} />
            <Route path="/student/invoices" element={<StudentInvoicesPage />} />
            <Route path="/student/invoices/:id" element={<StudentInvoiceDetailPage />} />
            <Route path="/student/invoices/:id/payment-callback" element={<PaymentCallbackPage />} />
            <Route path="/student/payments" element={<StudentPaymentsPage />} />
            <Route path="/student/notifications" element={<StudentNotificationsPage />} />
            <Route path="/student/classrooms" element={<StudentClassroomsPage />} />
            <Route path="/student/classrooms/:id" element={<StudentClassroomPage />} />

            {/* Sponsor organisations */}
            <Route path="/org" element={<OrgDashboard />} />
            <Route path="/org/enrollments" element={<OrgEnrollmentsPage />} />
            <Route path="/org/reports" element={<OrgReportsPage />} />

            {/* Shared */}
            <Route path="/profile" element={<ProfilePage />} />
            <Route path="/notifications" element={<StudentNotificationsPage />} />
          </Route>
          <Route path="*" element={<NotFound />} />
        </Routes>
      </Suspense>
    </>
  );
}
