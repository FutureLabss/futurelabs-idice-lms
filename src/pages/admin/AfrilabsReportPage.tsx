import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { PageHeader } from '@/components/shared/PageHeader';
import { StatCard } from '@/components/shared/StatCard';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Award, CheckCircle2, Clock, Download, Loader2, Printer, Signal, UserCheck, Users, Wallet } from 'lucide-react';
import { untypedRpc } from '@/lib/untypedRpc';
import { useHubFormat } from '@/lib/hubFormat';
import { useHub } from '@/hubs/HubProvider';
import { placesToFill, useProgramSessions } from '@/hooks/useProgramSessions';
import { useBarrierSummary } from '@/hooks/useBarriers';
import { BARRIER_CATEGORY_LABELS } from '@/lib/barriers';
import { formatDataMb } from '@/lib/dataSupport';
import { RUBRIC_LEVELS } from '@/lib/competency';
import { DEMOGRAPHIC_FIELDS, INTAKE_QUESTIONS, SURVEY_FIELDS, countsFor, type IntakeReport } from '@/lib/intake';
import {
  CERTIFICATION_TARGET_PCT, certificationRate, completionRate, criteriaText, rate, reportCsv, retentionRate, trackLabel,
  OUTCOME_DIMENSIONS, outcomeGroupLabel, outcomeRates, outcomeRowsFor, outcomeTracks,
  type CompetencyReport, type DataSupportReport, type OutcomesByProfile, type OutcomeTrack,
  type AfrilabsReport, type AfrilabsReportRow,
} from '@/lib/afrilabsReport';

const fmtPct = (v: number | null) => (v == null ? '—' : `${v}%`);

export default function AfrilabsReportPage() {
  const { data: sessions, loading: sessionsLoading } = useProgramSessions();
  const fmt = useHubFormat();
  const { settings } = useHub();
  const [picked, setPicked] = useState<string | null>(null);
  const sessionId = picked ?? sessions[0]?.id ?? null;

  const { data: report, isLoading, error } = useQuery({
    queryKey: ['afrilabs-report', sessionId],
    queryFn: async (): Promise<AfrilabsReport> => {
      const { data, error: err } = await untypedRpc('get_afrilabs_report', { p_session_id: sessionId });
      if (err) throw new Error(err.message);
      return data as AfrilabsReport;
    },
    enabled: Boolean(sessionId),
  });

  const { data: dataSupport } = useQuery({
    queryKey: ['afrilabs-data-support', sessionId],
    queryFn: async (): Promise<DataSupportReport> => {
      const { data, error: err } = await untypedRpc('get_data_support_report', { p_session_id: sessionId });
      if (err) throw new Error(err.message);
      return data as DataSupportReport;
    },
    enabled: Boolean(sessionId),
  });

  const { data: competencies } = useQuery({
    queryKey: ['afrilabs-competencies', sessionId],
    queryFn: async (): Promise<CompetencyReport> => {
      const { data, error: err } = await untypedRpc('get_competency_report', { p_session_id: sessionId });
      if (err) throw new Error(err.message);
      return data as CompetencyReport;
    },
    enabled: Boolean(sessionId),
  });

  const { data: intake } = useQuery({
    queryKey: ['afrilabs-intake', sessionId],
    queryFn: async (): Promise<IntakeReport> => {
      const { data, error: err } = await untypedRpc('get_intake_report', { p_session_id: sessionId });
      if (err) throw new Error(err.message);
      return data as IntakeReport;
    },
    enabled: Boolean(sessionId),
  });

  const { data: outcomes } = useQuery({
    queryKey: ['afrilabs-outcomes-by-profile', sessionId],
    queryFn: async (): Promise<OutcomesByProfile> => {
      const { data, error: err } = await untypedRpc('get_outcomes_by_profile', { p_session_id: sessionId });
      if (err) throw new Error(err.message);
      return data as OutcomesByProfile;
    },
    enabled: Boolean(sessionId),
  });

  const download = () => {
    if (!report) return;
    const blob = new Blob([reportCsv(report, dataSupport ?? null, competencies ?? null, intake ?? null, outcomes ?? null)], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `afrilabs-report-${report.session.name.toLowerCase().replace(/[^a-z0-9]+/g, '-')}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  };

  if (sessionsLoading) return <Loader2 className="h-6 w-6 animate-spin text-primary" />;
  if (sessions.length === 0) {
    return (
      <div>
        <PageHeader title="AfriLabs report" description="Recruitment, completion and certification for each programme session." />
        <p className="text-muted-foreground">
          Create a session first at <Link to="/admin/sessions" className="text-primary hover:underline">Sessions &amp; Tracks</Link>,
          and set it on the session's cohorts.
        </p>
      </div>
    );
  }

  const total = report?.rows.find((r) => r.is_total);
  const tracks = report?.rows.filter((r) => !r.is_total) ?? [];
  const s = report?.session;
  const places = s ? placesToFill(s.enrolment_target, s.attrition_buffer_pct) : null;
  const certRate = total ? certificationRate(total) : null;
  const criteria = report
    ? criteriaText({ ...report.criteria, requires_competencies: settings.certificate_requires_competencies })
    : [];

  return (
    <div>
      <PageHeader
        title="AfriLabs report"
        description="IDICE South-South: recruitment, completion and certification for one session, by track. Counts only; no learner is named."
        actions={
          <div className="flex gap-2 print:hidden">
            <Button variant="outline" onClick={() => window.print()} disabled={!report}><Printer className="h-4 w-4 mr-2" />Print</Button>
            <Button onClick={download} disabled={!report}><Download className="h-4 w-4 mr-2" />CSV</Button>
          </div>
        }
      />

      <div className="mb-6 max-w-xs print:hidden">
        <Label htmlFor="report-session">Session</Label>
        <Select value={sessionId ?? undefined} onValueChange={setPicked}>
          <SelectTrigger id="report-session" className="mt-1.5"><SelectValue /></SelectTrigger>
          <SelectContent>{sessions.map((x) => <SelectItem key={x.id} value={x.id}>{x.name}</SelectItem>)}</SelectContent>
        </Select>
      </div>

      {isLoading ? (
        <Loader2 className="h-6 w-6 animate-spin text-primary" />
      ) : error ? (
        <p className="text-destructive">{(error as Error).message}</p>
      ) : report && total && s ? (
        <div className="space-y-8">
          <div>
            <h2 className="text-xl font-semibold">{s.name}</h2>
            <p className="text-sm text-muted-foreground">
              {s.start_date ? fmt.date(s.start_date) : 'No start date'} – {s.end_date ? fmt.date(s.end_date) : 'no end date'}
              {' · '}generated {fmt.date(report.generated_at, { dateStyle: 'medium', timeStyle: 'short' })}
            </p>
          </div>

          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            <StatCard
              title={places != null ? `Enrolled of ${places} places` : 'Enrolled'}
              value={total.enrolled}
              icon={Users}
              trend={s.enrolment_target != null
                ? `Target ${s.enrolment_target} + ${s.attrition_buffer_pct}% buffer${total.applied ? ` · ${total.applied} more applied` : ''}`
                : 'No target set'}
              trendUp={places != null && total.enrolled >= places}
            />
            <StatCard title={`Completers (${fmtPct(completionRate(total))} of enrolled)`} value={total.completers} icon={CheckCircle2} />
            <StatCard
              title="Certified, of completers"
              value={fmtPct(certRate)}
              icon={Award}
              trend={`Target ${CERTIFICATION_TARGET_PCT}% · ${total.certified} certified`}
              trendUp={certRate != null && certRate >= CERTIFICATION_TARGET_PCT}
            />
            <StatCard title={`Retention (${total.dropped} dropped)`} value={fmtPct(retentionRate(total))} icon={UserCheck} />
          </div>

          <section>
            <h3 className="mb-2 font-semibold">Recruitment and completion by track</h3>
            <ReportTable rows={[...tracks, total]} columns={[
              ['Cohorts', (r) => r.cohorts],
              ['Enrolled', (r) => r.enrolled],
              ['Active', (r) => r.active],
              ['Dropped', (r) => r.dropped],
              ['Avg attendance', (r) => (r.avg_attendance_pct == null ? '—' : `${r.avg_attendance_pct}%`)],
              ['Met attendance', (r) => r.met_attendance],
              ['All assignments', (r) => r.met_assignments],
              ['Capstone', (r) => r.met_capstone],
              ['Completers', (r) => r.completers],
              ['Certified', (r) => r.certified],
              ['Cert. rate', (r) => fmtPct(certificationRate(r))],
            ]} />
          </section>

          <section>
            <h3 className="mb-2 font-semibold">Following up inactive learners</h3>
            <ReportTable rows={[...tracks, total]} columns={[
              ['Flagged inactive', (r) => r.flagged_learners],
              ['Drop-off cases', (r) => r.dropout_cases],
              ['Re-engaged', (r) => r.dropout_reengaged],
              ['Outreach messages', (r) => r.outreach_messages],
            ]} />
            <p className="mt-2 text-xs text-muted-foreground">
              Learners are flagged when they miss the cohort's last two classes or an assignment is 12 hours overdue. A drop-off case opens after{' '}
              {report.criteria.dropout_days} days without attendance, and the learner is sent a link to rejoin or withdraw. Re-engaged means they returned, asked to rejoin, or
              moved to another cohort.
            </p>
          </section>

          {outcomes && <OutcomesSection o={outcomes} />}

          {competencies && <CompetencySection cr={competencies} />}

          {dataSupport && <DataSupportSection ds={dataSupport} />}

          <BarrierSection sessionId={sessionId} />

          {intake && <LearnerProfileSection ir={intake} />}

          <section className="rounded-xl border p-5 text-sm">
            <h3 className="mb-2 font-semibold">How completion is verified</h3>
            {criteria.length > 0 ? (
              <p>A learner completes with {criteria.join(', ')}.</p>
            ) : (
              <p className="text-warning">No completion criteria are switched on (Settings → Certificate), so every learner counts as a completer.</p>
            )}
            <ul className="mt-2 list-disc space-y-1 pl-5 text-muted-foreground">
              <li>Attendance is recorded in the LMS for each class, by the learner with a time-limited class code or by the tutor. Only classes held so far count, and cancelled classes don't.</li>
              <li>Assignments and the capstone are submitted and graded in the LMS.</li>
              <li>The same rule decides whether a certificate can be issued, so this report and the certificates cannot disagree. Only the owner can override it, with a recorded reason.</li>
              <li>Every certificate has a code that anyone can check on the public verification page.</li>
            </ul>
          </section>
        </div>
      ) : null}
    </div>
  );
}

function CompetencySection({ cr }: { cr: CompetencyReport }) {
  if (cr.competencies.length === 0) {
    return (
      <section>
        <h3 className="mb-2 font-semibold">Competencies</h3>
        <p className="text-sm text-muted-foreground">
          No competencies are set for this session's programmes. Add them on the programme's Competencies tab
          and link them to assignment rubrics.
        </p>
      </section>
    );
  }
  return (
    <section className="space-y-4">
      <h3 className="font-semibold">Competencies</h3>
      <ReportTable rows={cr.tracks} columns={[
        ['Learners', (r) => r.learners],
        ['Assessed', (r) => r.assessed],
        ['Avg. demonstrated', (r) => (r.avg_demonstrated_pct == null ? '—' : `${r.avg_demonstrated_pct}%`)],
        ['Demonstrated all', (r) => r.demonstrated_all],
      ]} />
      <div className="overflow-x-auto rounded-xl border">
        <table className="w-full text-sm">
          <thead className="bg-muted/40 text-left text-xs text-muted-foreground">
            <tr>
              <th className="px-3 py-2 font-medium">Competency</th>
              {['Learners', 'Assessed', 'Demonstrated', ...RUBRIC_LEVELS.map((l) => l.label)].map((h) =>
                <th key={h} className="px-3 py-2 text-right font-medium">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {cr.competencies.map((c) => (
              <tr key={c.id} className="border-t">
                <td className="px-3 py-2">
                  {c.name}
                  <span className="block text-xs text-muted-foreground">
                    {c.program_name} · {c.track_level ? trackLabel({ track_level: c.track_level, is_total: false }) : 'All tracks'}
                  </span>
                </td>
                <td className="px-3 py-2 text-right">{c.learners}</td>
                <td className="px-3 py-2 text-right">{c.assessed}</td>
                <td className="px-3 py-2 text-right">
                  {c.demonstrated}
                  {c.assessed > 0 && <span className="ml-1 text-xs text-muted-foreground">({fmtPct(rate(c.demonstrated, c.assessed))} of assessed)</span>}
                </td>
                {c.levels.map((n, i) => <td key={i} className="px-3 py-2 text-right">{n}</td>)}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className="text-xs text-muted-foreground">
        Tutors rate each rubric criterion of an assignment on four levels, and every criterion of a rubric must be rated before the work
        is graded. A learner has demonstrated a competency when their best rating on graded work is Competent or Advanced. A competency
        counts for a learner when it is set for all tracks or for the learner's track. Level columns count learners by their best rating.
      </p>
    </section>
  );
}

function DataSupportSection({ ds }: { ds: DataSupportReport }) {
  const fmt = useHubFormat();
  const t = ds.total;
  const money = (n: number) => fmt.money(n);
  if (ds.milestones.length === 0) {
    return (
      <section>
        <h3 className="mb-2 font-semibold">Data support</h3>
        <p className="text-sm text-muted-foreground">
          No data support milestones are set for this session. Set them at{' '}
          <Link to="/admin/data-support" className="text-primary hover:underline">Data Support</Link>.
        </p>
      </section>
    );
  }
  return (
    <section className="space-y-4">
      <h3 className="font-semibold">Data support</h3>
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard title="Learners who received data" value={t.learners_supported} icon={Users}
          trend={`${fmtPct(rate(t.learners_supported, t.learners))} of ${t.learners} learners`} trendUp />
        <StatCard title="Data sent" value={formatDataMb(t.mb_sent)} icon={Signal} trend={`${t.awards_sent} bundle${t.awards_sent === 1 ? '' : 's'}`} trendUp />
        <StatCard title="Cost of data sent" value={money(t.cost_sent)} icon={Wallet}
          trend={t.cost_unknown ? `${t.cost_unknown} bundle${t.cost_unknown === 1 ? '' : 's'} with no cost recorded` : undefined} />
        <StatCard title="Approved, not yet sent" value={t.approved_pending} icon={Clock}
          trend={t.approved_pending ? `${formatDataMb(t.mb_pending)} · ${money(t.cost_pending)}` : undefined} />
      </div>

      <div className="overflow-x-auto rounded-xl border">
        <table className="w-full text-sm">
          <thead className="bg-muted/40 text-left text-xs text-muted-foreground">
            <tr>
              <th className="px-3 py-2 font-medium">Track</th>
              {['Learners', 'Received data', 'Share', 'Data sent', 'Cost', 'Approved, to send'].map((h) =>
                <th key={h} className="px-3 py-2 text-right font-medium">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {[...ds.tracks.map((r) => ({ ...r, label: trackLabel({ track_level: r.track_level, is_total: false }), total: false })),
              { ...t, track_level: null, label: 'All tracks', total: true }].map((r) => (
              <tr key={r.total ? 'total' : r.track_level ?? 'none'} className={`border-t ${r.total ? 'font-semibold' : ''}`}>
                <td className="px-3 py-2">{r.label}</td>
                <td className="px-3 py-2 text-right">{r.learners}</td>
                <td className="px-3 py-2 text-right">{r.learners_supported}</td>
                <td className="px-3 py-2 text-right">{fmtPct(rate(r.learners_supported, r.learners))}</td>
                <td className="px-3 py-2 text-right">{formatDataMb(r.mb_sent)}</td>
                <td className="px-3 py-2 text-right">{money(r.cost_sent)}</td>
                <td className="px-3 py-2 text-right">{r.approved_pending}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <div className="overflow-x-auto rounded-xl border">
        <table className="w-full text-sm">
          <thead className="bg-muted/40 text-left text-xs text-muted-foreground">
            <tr>
              <th className="px-3 py-2 font-medium">Milestone</th>
              {['Bundle', 'Covered', 'Meet it now', 'Approved, to send', 'Sent', 'Declined', 'Data sent', 'Cost'].map((h) =>
                <th key={h} className="px-3 py-2 text-right font-medium">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {ds.milestones.map((m) => (
              <tr key={m.id} className="border-t">
                <td className="px-3 py-2">{m.title}</td>
                <td className="px-3 py-2 text-right">{formatDataMb(m.data_mb)}</td>
                <td className="px-3 py-2 text-right">{m.covered}</td>
                <td className="px-3 py-2 text-right">{m.met}</td>
                <td className="px-3 py-2 text-right">{m.approved}</td>
                <td className="px-3 py-2 text-right">{m.sent}</td>
                <td className="px-3 py-2 text-right">{m.declined}</td>
                <td className="px-3 py-2 text-right">{formatDataMb(m.mb_sent)}</td>
                <td className="px-3 py-2 text-right">{money(m.cost_sent)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className="text-xs text-muted-foreground">
        Learners earn a data bundle by reaching a milestone (attendance, classes attended, assignments or the capstone), checked in the LMS
        from the same records as completion. Each learner sees the milestones and their own progress. The team approves only learners
        who meet a milestone, and records each bundle sent with the number it went to.
        {t.median_days_to_send != null && ` Approved data reached learners in a median of ${t.median_days_to_send} days.`}
        {t.declined > 0 && ` ${t.declined} award${t.declined === 1 ? ' was' : 's were'} declined, each with a reason given to the learner.`}
      </p>
    </section>
  );
}

function BarrierSection({ sessionId }: { sessionId: string | null }) {
  const { data } = useBarrierSummary(sessionId, Boolean(sessionId));
  if (!data) return null;
  return (
    <section>
      <h3 className="mb-2 font-semibold">Participation barriers</h3>
      {data.reported === 0 ? (
        <p className="text-sm text-muted-foreground">No learner in this session has reported a barrier.</p>
      ) : (
        <div className="overflow-x-auto rounded-xl border">
          <table className="w-full text-sm">
            <thead className="bg-muted/40 text-left text-xs text-muted-foreground">
              <tr>
                <th className="px-3 py-2 font-medium">Barrier</th>
                {['Reported', 'Open', 'Resolved', 'Not resolved', 'May leave'].map((h) =>
                  <th key={h} className="px-3 py-2 text-right font-medium">{h}</th>)}
              </tr>
            </thead>
            <tbody>
              {data.categories.filter((c) => c.reported > 0).map((c) => (
                <tr key={c.category} className="border-t">
                  <td className="px-3 py-2">{BARRIER_CATEGORY_LABELS[c.category] ?? c.category}</td>
                  <td className="px-3 py-2 text-right">{c.reported}</td>
                  <td className="px-3 py-2 text-right">{c.open}</td>
                  <td className="px-3 py-2 text-right">{c.resolved}</td>
                  <td className="px-3 py-2 text-right">{c.not_resolved}</td>
                  <td className="px-3 py-2 text-right">{c.may_leave}</td>
                </tr>
              ))}
              <tr className="border-t font-semibold">
                <td className="px-3 py-2">All barriers</td>
                <td className="px-3 py-2 text-right">{data.reported}</td>
                <td className="px-3 py-2 text-right">{data.open}</td>
                <td className="px-3 py-2 text-right">{data.resolved}</td>
                <td className="px-3 py-2 text-right">{data.not_resolved}</td>
                <td className="px-3 py-2 text-right">{data.categories.reduce((n, c) => n + c.may_leave, 0)}</td>
              </tr>
            </tbody>
          </table>
        </div>
      )}
      <p className="mt-2 text-xs text-muted-foreground">
        Learners report barriers in the LMS and see every reply and the outcome. Closing a report always tells the learner why.
        {data.reported > 0 && ` ${data.learners} learners reported. Median time to first response: ${data.median_days_to_respond ?? '—'} days.`}
        {` The team published ${data.actions} "You said, we did" update${data.actions === 1 ? '' : 's'} to learners.`}
      </p>
    </section>
  );
}

function ReportTable<R extends Pick<AfrilabsReportRow, 'track_level' | 'is_total'>>({ rows, columns }: {
  rows: R[];
  columns: [string, (r: R) => string | number][];
}) {
  return (
    <div className="overflow-x-auto rounded-xl border">
      <table className="w-full text-sm">
        <thead className="bg-muted/40 text-left text-xs text-muted-foreground">
          <tr>
            <th className="px-3 py-2 font-medium">Track</th>
            {columns.map(([h]) => <th key={h} className="px-3 py-2 text-right font-medium">{h}</th>)}
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.is_total ? 'total' : r.track_level ?? 'none'} className={`border-t ${r.is_total ? 'font-semibold' : ''}`}>
              <td className="px-3 py-2">{trackLabel(r)}</td>
              {columns.map(([h, get]) => <td key={h} className="px-3 py-2 text-right">{get(r)}</td>)}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function LearnerProfileSection({ ir }: { ir: IntakeReport }) {
  const fmt = useHubFormat();
  const money = (n: number) => fmt.money(n);
  const answered = ir.counts.some((c) => c.field === 'gender' && c.value !== 'not_answered');
  const block = (field: string) => (
    <div key={field} className="rounded-lg border border-border">
      <h4 className="border-b border-border bg-muted/40 px-3 py-2 text-sm font-semibold">{INTAKE_QUESTIONS[field]}</h4>
      <table className="w-full text-sm">
        <tbody>
          {countsFor(field, ir.counts, money).filter((r) => field !== 'state' || r.n !== 0).map((r) => (
            <tr key={r.value} className="border-t border-border first:border-t-0">
              <td className="px-3 py-1.5">{r.label}</td>
              <td className="px-3 py-1.5 text-right tabular-nums">{r.n ?? <span className="text-muted-foreground">Hidden</span>}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
  return (
    <section>
      <h3 className="mb-1 font-semibold">Learner profile</h3>
      <p className="mb-3 text-sm text-muted-foreground">
        {ir.learners} learners. From the optional &quot;Before you start&quot; questions. Groups of fewer than 5 are hidden, and so is one more group where needed, so no learner can be identified.
      </p>
      {!answered && ir.learners > 0 && <p className="mb-3 text-sm text-muted-foreground">No learner in this session has answered yet.</p>}
      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">{[...DEMOGRAPHIC_FIELDS, ...SURVEY_FIELDS].map(block)}</div>
    </section>
  );
}

function OutcomesSection({ o }: { o: OutcomesByProfile }) {
  const [track, setTrack] = useState<OutcomeTrack>('all');
  const tracks = outcomeTracks(o);
  const hidden = <span className="text-muted-foreground">Hidden</span>;
  const n = (v: number | null) => (v == null ? hidden : v);
  return (
    <section>
      <h3 className="mb-1 font-semibold">Completion by gender, age group, disability and state</h3>
      <p className="mb-3 text-sm text-muted-foreground">
        From the optional &quot;Before you start&quot; answers, by the same completion rule as above, so each breakdown adds up to the total.
        Groups of fewer than {o.min_group} are hidden, and so are other groups where needed, across tracks too, so no hidden figure can be
        worked out from the others and no learner can be identified. States with fewer than {o.min_group} learners in the session are combined.
      </p>
      {tracks.length > 0 && (
        <div role="group" aria-label="Track" className="mb-3 flex flex-wrap gap-2 print:hidden">
          {(['all', ...tracks] as OutcomeTrack[]).map((t) => (
            <Button
              key={t ?? 'none'} size="sm" variant={track === t ? 'default' : 'outline'} aria-pressed={track === t}
              onClick={() => setTrack(t)}
            >
              {trackLabel({ track_level: t === 'all' ? null : t, is_total: t === 'all' })}
            </Button>
          ))}
        </div>
      )}
      <div className="grid gap-4 xl:grid-cols-2">
        {OUTCOME_DIMENSIONS.map(([dim, title]) => {
          const rows = outcomeRowsFor(o, dim, track);
          return (
            <div key={dim} className="overflow-x-auto rounded-lg border border-border">
              <table className="w-full text-sm" aria-label={`Completion by ${title.toLowerCase()}`}>
                <caption className="sr-only">{trackLabel({ track_level: track === 'all' ? null : track, is_total: track === 'all' })}</caption>
                <thead className="bg-muted/50 text-left text-xs uppercase text-muted-foreground">
                  <tr>
                    <th className="px-3 py-2">{title}</th>
                    <th className="px-3 py-2 text-right">Enrolled</th>
                    <th className="px-3 py-2 text-right">Dropped</th>
                    <th className="px-3 py-2 text-right">Completers</th>
                    <th className="px-3 py-2 text-right">Completion</th>
                    <th className="px-3 py-2 text-right">Certified</th>
                    <th className="px-3 py-2 text-right">Cert. rate</th>
                  </tr>
                </thead>
                <tbody>
                  {rows.map((r) => {
                    const x = outcomeRates(r);
                    return (
                      <tr key={r.value} className="border-t border-border">
                        <td className="px-3 py-1.5">{outcomeGroupLabel(r)}</td>
                        <td className="px-3 py-1.5 text-right tabular-nums">{n(r.enrolled)}</td>
                        <td className="px-3 py-1.5 text-right tabular-nums">{n(r.dropped)}</td>
                        <td className="px-3 py-1.5 text-right tabular-nums">{n(r.completers)}</td>
                        <td className="px-3 py-1.5 text-right tabular-nums">{r.hidden ? hidden : fmtPct(x.completion)}</td>
                        <td className="px-3 py-1.5 text-right tabular-nums">{n(r.certified)}</td>
                        <td className="px-3 py-1.5 text-right tabular-nums">{r.hidden ? hidden : fmtPct(x.certification)}</td>
                      </tr>
                    );
                  })}
                  {rows.length === 0 && (
                    <tr><td colSpan={7} className="px-3 py-4 text-center text-muted-foreground">{track === 'all' ? 'No learners in this session.' : 'No learners in this track.'}</td></tr>
                  )}
                </tbody>
              </table>
            </div>
          );
        })}
      </div>
    </section>
  );
}
