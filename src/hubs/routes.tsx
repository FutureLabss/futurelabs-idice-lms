// Routes. Single tenant: one hub, one host, plain paths (/admin, /student/...).
// Public pages (sign in, enrol, certificate, reconnect…) sit outside
// <HubProvider>; everything else is inside it.
import { lazy, Suspense, useEffect, type ReactNode } from 'react';
import { Navigate, Outlet, Route, Routes, useLocation, useParams } from 'react-router-dom';
import { AppLayout } from '@/components/layout/AppLayout';
import { useAuth } from '@/hooks/useAuth';
import { HubProvider, useHub, type HubRole } from '@/hubs/HubProvider';
import { managerMayOpen } from '@/hubs/managerPaths';
import { usePublicHub } from '@/hubs/usePublicHub';
import { activeFormat, setActiveFormat } from '@/lib/hubFormat';

// --- public pages -------------------------------------------------------------
const LoginPage = lazy(() => import('@/pages/auth/LoginPage'));
const ResetPasswordPage = lazy(() => import('@/pages/auth/ResetPasswordPage'));
const SetPasswordPage = lazy(() => import('@/pages/auth/SetPasswordPage'));
const ReconnectPage = lazy(() => import('@/pages/public/ReconnectPage'));
const CertificatePage = lazy(() => import('@/pages/public/CertificatePage'));
const EnrollPage = lazy(() => import('@/pages/public/EnrollPage'));
const AfrilabsReportPage = lazy(() => import('@/pages/admin/AfrilabsReportPage'));
const SessionsPage = lazy(() => import('@/pages/admin/SessionsPage'));
const DataSupportPage = lazy(() => import('@/pages/admin/DataSupportPage'));
const BarriersPage = lazy(() => import('@/pages/admin/BarriersPage'));
const BeforeYouStartSummaryPage = lazy(() => import('@/pages/admin/BeforeYouStartSummaryPage'));
const LearnerPage = lazy(() => import('@/pages/admin/LearnerPage'));
const CompetenciesPage = lazy(() => import('@/pages/admin/CompetenciesPage'));
const PrivacyPage = lazy(() => import('@/pages/public/PrivacyPage'));
const ReportConcernPage = lazy(() => import('@/pages/shared/ReportConcernPage'));
const SafeguardingCasesPage = lazy(() => import('@/pages/shared/SafeguardingCasesPage'));
const StudentSignupPage = lazy(() => import('@/pages/public/StudentSignupPage'));
const AcceptInvitationPage = lazy(() => import('@/pages/public/AcceptInvitationPage'));
const NotFound = lazy(() => import('@/pages/NotFound'));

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
const AuditLogPage = lazy(() => import('@/pages/admin/AuditLogPage'));
const ActivityReportPage = lazy(() => import('@/pages/admin/ActivityReportPage'));
const ManageAdminsPage = lazy(() => import('@/pages/admin/ManageAdminsPage'));
const SettingsPage = lazy(() => import('@/pages/admin/SettingsPage'));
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
const StaffBarriersPage = lazy(() => import('@/pages/staff/StaffBarriersPage'));
const StudentDashboard = lazy(() => import('@/pages/student/StudentDashboard'));
const StudentInvoicesPage = lazy(() => import('@/pages/student/StudentInvoicesPage'));
const StudentInvoiceDetailPage = lazy(() => import('@/pages/student/StudentInvoiceDetailPage'));
const PaymentCallbackPage = lazy(() => import('@/pages/student/PaymentCallbackPage'));
const StudentPaymentsPage = lazy(() => import('@/pages/student/StudentPaymentsPage'));
const StudentNotificationsPage = lazy(() => import('@/pages/student/StudentNotificationsPage'));
const StudentClassroomsPage = lazy(() => import('@/pages/student/StudentClassroomsPage'));
const StudentClassroomPage = lazy(() => import('@/pages/student/StudentClassroomPage'));
const StudentDataSupportPage = lazy(() => import('@/pages/student/StudentDataSupportPage'));
const StudentBarriersPage = lazy(() => import('@/pages/student/StudentBarriersPage'));
const BeforeYouStartPage = lazy(() => import('@/pages/student/BeforeYouStartPage'));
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
  return <HubFormat><HubRoutes /></HubFormat>;
}

// Public pages (enrol, certificate, reconnect…) format money and dates in the
// hub's currency/locale before anyone signs in; HubProvider then replaces this
// with the full settings.
function HubFormat({ children }: { children: ReactNode }) {
  const { hub, loading } = usePublicHub();
  if (loading) return <PageSpinner />;
  if (hub && !activeFormat()) setActiveFormat(hub);
  return <>{children}</>;
}

function HubRoutes() {
  return (
    <Suspense fallback={<PageSpinner />}>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="/enroll" element={<EnrollPage />} />
        <Route path="/privacy" element={<PrivacyPage />} />
        <Route path="/certificate/:code" element={<CertificatePage />} />
        <Route path="/reconnect/:token" element={<ReconnectPage />} />
        <Route path="/students/:id" element={<StudentSignupPage />} />
        <Route path="/enroll/complete/:id" element={<LegacyEnrollRedirect />} />
        <Route path="/accept-invitation" element={<AcceptInvitationPage />} />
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

/** Where each role lands */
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

// Admin section: owners/admins everywhere; training managers on MANAGER_PATHS
// (src/hubs/managerPaths.ts); marketing on CRM.
function AdminGuard() {
  const { hasRole } = useHub();
  const { pathname } = useLocation();
  if (hasRole('owner', 'admin')) return <Outlet />;
  if (hasRole('manager') && managerMayOpen(pathname)) return <Outlet />;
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
const APP_SECTIONS = ['/admin', '/staff', '/student', '/org', '/profile', '/notifications', '/safeguarding'];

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
              <Route path="/admin/audit-logs" element={<AuditLogPage />} />
              <Route path="/admin/activity" element={<ActivityReportPage />} />
              <Route path="/admin/manage-admins" element={<ManageAdminsPage />} />
              <Route path="/admin/settings" element={<SettingsPage />} />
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
              <Route path="/admin/sessions" element={<SessionsPage />} />
              <Route path="/admin/data-support" element={<DataSupportPage />} />
              <Route path="/admin/barriers" element={<BarriersPage />} />
              <Route path="/admin/before-you-start" element={<BeforeYouStartSummaryPage />} />
              <Route path="/admin/learners/:enrollmentId" element={<LearnerPage />} />
              <Route path="/admin/competencies" element={<CompetenciesPage />} />
              <Route path="/admin/reports/afrilabs" element={<AfrilabsReportPage />} />
              <Route path="/admin/staff-invitations" element={<StaffInvitationsAdminPage />} />
            </Route>

            {/* Staff */}
            <Route path="/staff/invoices" element={<StaffInvoicesPage />} />
            <Route path="/staff/classrooms" element={<StaffClassroomsPage />} />
            <Route path="/staff/barriers" element={<StaffBarriersPage />} />
            <Route path="/staff/classrooms/:id" element={<ClassroomWorkspacePage />} />
            <Route path="/staff/assignments/:id" element={<AssignmentDetailPage />} />
            <Route path="/staff/presentations/:id" element={<PresentationDetailPage />} />
            <Route path="/staff/invitations" element={<StaffInvitationsPage />} />

            {/* Everyone signed in: report a concern; leads work the cases */}
            <Route path="/safeguarding" element={<ReportConcernPage />} />
            <Route path="/safeguarding/cases" element={<SafeguardingCasesPage />} />

            {/* Student */}
            <Route path="/student" element={<StudentDashboard />} />
            <Route path="/student/invoices" element={<StudentInvoicesPage />} />
            <Route path="/student/invoices/:id" element={<StudentInvoiceDetailPage />} />
            <Route path="/student/invoices/:id/payment-callback" element={<PaymentCallbackPage />} />
            <Route path="/student/payments" element={<StudentPaymentsPage />} />
            <Route path="/student/notifications" element={<StudentNotificationsPage />} />
            <Route path="/student/classrooms" element={<StudentClassroomsPage />} />
            <Route path="/student/classrooms/:id" element={<StudentClassroomPage />} />
            <Route path="/student/data-support" element={<StudentDataSupportPage />} />
            <Route path="/student/barriers" element={<StudentBarriersPage />} />
            <Route path="/student/before-you-start" element={<BeforeYouStartPage />} />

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
