// Training managers reach the admin section only under these paths: the classroom,
// cohort, session, certificate, dropout, data-support, barrier, before-you-start, learner, competency and AfriLabs report
// pages (their documented duties). AdminGuard enforces it; the manager sidebar links
// only to these.
export const MANAGER_PATHS = [
  '/admin/classrooms', '/admin/cohorts', '/admin/sessions', '/admin/data-support', '/admin/barriers', '/admin/before-you-start',
  '/admin/learners', '/admin/competencies',
  '/admin/reports/afrilabs', '/admin/certificates', '/admin/dropouts', '/admin/assignments', '/admin/presentations',
];

/**
 * Where a learner's name links. Owners and admins get the full enrolment page;
 * managers get the learner page, which has no invoices or payments.
 */
export const learnerPath = (enrollmentId: string, canOpenEnrolment: boolean) =>
  canOpenEnrolment ? `/admin/enrollments/${enrollmentId}` : `/admin/learners/${enrollmentId}`;

export const managerMayOpen = (pathname: string) => MANAGER_PATHS.some((p) => pathname.startsWith(p));
