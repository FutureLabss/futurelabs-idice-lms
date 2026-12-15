-- =============================================================================
-- Competency rubrics (IDICE programme: "assessment must demonstrate applied skills
-- and knowledge, not theory alone"; "specify … competency-based assessment … for
-- each relevant track").
--
-- * competencies: a programme's framework, the applied skills a learner must show.
--   A competency may apply to one track (cohorts.track_level) or to all.
-- * rubric_criteria: what an assignment assesses, each criterion optionally tied to
--   a competency.
-- * rubric_ratings: a tutor's rating of one submission against one criterion, on a
--   fixed four-level scale: 1 Not yet, 2 Developing, 3 Competent, 4 Advanced.
--   Written only by grade_submission(), which grades the whole rubric at once.
-- * get_competency_profile(): per competency, the best level a learner has shown,
--   with the graded work that evidences it. Level 3 or above = demonstrated.
-- =============================================================================

create table public.competencies (
  id           uuid primary key default gen_random_uuid(),
  hub_id       uuid not null references public.hubs (id),
  program_id   uuid not null,
  name         text not null check (length(btrim(name)) between 1 and 120),
  description  text check (length(description) <= 1000),
  track_level  text check (track_level in ('foundation', 'intermediate', 'advanced')),
  position     integer not null default 0,
  archived_at  timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, program_id) references public.programs (hub_id, id) on delete cascade
);
create unique index competencies_name_idx on public.competencies (hub_id, program_id, lower(btrim(name)));
create index competencies_program_idx on public.competencies (hub_id, program_id, position);
create trigger competencies_hub before insert or update of program_id on public.competencies
  for each row execute function public.inherit_hub_id('programs', 'program_id');
create trigger update_competencies_updated_at before update on public.competencies
  for each row execute function public.update_updated_at_column();

alter table public.competencies enable row level security;
create policy "Hub members read competencies" on public.competencies for select
  using (hub_id = (select current_hub_id()));
create policy "Leads manage competencies" on public.competencies for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));
grant select, insert, update, delete on public.competencies to authenticated;

-- -----------------------------------------------------------------------------
create table public.rubric_criteria (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  assignment_id  uuid not null,
  competency_id  uuid,
  title          text not null check (length(btrim(title)) between 1 and 200),
  description    text check (length(description) <= 1000),
  position       integer not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, assignment_id) references public.assignments (hub_id, id) on delete cascade,
  foreign key (hub_id, competency_id) references public.competencies (hub_id, id) on delete set null (competency_id)
);
create index rubric_criteria_assignment_idx on public.rubric_criteria (hub_id, assignment_id, position);
create index rubric_criteria_competency_idx on public.rubric_criteria (hub_id, competency_id);
create trigger rubric_criteria_hub before insert or update of assignment_id on public.rubric_criteria
  for each row execute function public.inherit_hub_id('assignments', 'assignment_id');
create trigger update_rubric_criteria_updated_at before update on public.rubric_criteria
  for each row execute function public.update_updated_at_column();

-- Reading a criterion follows reading its assignment (the subquery runs under the
-- assignments policies: learners see published ones in their cohort). Writing it
-- follows writing the assignment.
alter table public.rubric_criteria enable row level security;
create policy "Readers of the assignment read its rubric" on public.rubric_criteria for select
  using (hub_id = (select current_hub_id())
         and exists (select 1 from assignments a where a.hub_id = rubric_criteria.hub_id and a.id = rubric_criteria.assignment_id));
create policy "Assignment authors manage its rubric" on public.rubric_criteria for all
  using (hub_id = (select current_hub_id())
         and exists (select 1 from assignments a
                     where a.hub_id = rubric_criteria.hub_id and a.id = rubric_criteria.assignment_id
                       and ((select has_any_hub_role('{owner,admin}'))
                            or a.classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[]))))
  with check (hub_id = (select current_hub_id())
         and exists (select 1 from assignments a
                     where a.hub_id = rubric_criteria.hub_id and a.id = rubric_criteria.assignment_id
                       and ((select has_any_hub_role('{owner,admin}'))
                            or a.classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[]))));
grant select, insert, update, delete on public.rubric_criteria to authenticated;

-- -----------------------------------------------------------------------------
create table public.rubric_ratings (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  submission_id  uuid not null,
  criterion_id   uuid not null,
  level          smallint not null check (level between 1 and 4),
  comment        text check (length(comment) <= 1000),
  rated_by       uuid references auth.users (id) on delete set null,
  rated_at       timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, submission_id, criterion_id),
  foreign key (hub_id, submission_id) references public.assignment_submissions (hub_id, id) on delete cascade,
  foreign key (hub_id, criterion_id)  references public.rubric_criteria (hub_id, id) on delete cascade
);
create index rubric_ratings_criterion_idx on public.rubric_ratings (hub_id, criterion_id);
create trigger rubric_ratings_hub before insert or update of submission_id on public.rubric_ratings
  for each row execute function public.inherit_hub_id('assignment_submissions', 'submission_id');

-- Read only: the learner once their work is graded, and whoever can read the
-- submission as staff or admin (the subquery runs under the submission policies).
alter table public.rubric_ratings enable row level security;
create policy "Learners read ratings of their graded work" on public.rubric_ratings for select
  using (hub_id = (select current_hub_id())
         and exists (select 1 from assignment_submissions s
                     where s.hub_id = rubric_ratings.hub_id and s.id = rubric_ratings.submission_id
                       and s.student_id = (select auth.uid()) and s.status = 'graded'));
create policy "Staff and admins read ratings" on public.rubric_ratings for select
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin,manager}'))
              or exists (select 1 from assignment_submissions s
                         where s.hub_id = rubric_ratings.hub_id and s.id = rubric_ratings.submission_id
                           and s.classroom_id = any ((select my_staff_classroom_ids())::uuid[]))));
grant select on public.rubric_ratings to authenticated;

-- Once a criterion has been used to rate work, it is evidence: it cannot be
-- deleted or pointed at another competency (deleting the whole assignment still
-- cascades, as the assignment is gone by the time this runs).
create or replace function public.guard_rated_criterion() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from rubric_ratings r where r.hub_id = old.hub_id and r.criterion_id = old.id)
     and exists (select 1 from assignments a where a.hub_id = old.hub_id and a.id = old.assignment_id) then
    if tg_op = 'DELETE' then
      raise exception 'This criterion has been used to grade work and cannot be removed' using errcode = '23503';
    elsif new.competency_id is distinct from old.competency_id then
      raise exception 'This criterion has been used to grade work, so its competency cannot change' using errcode = '23503';
    end if;
  end if;
  return coalesce(new, old);
end $$;
create trigger trg_guard_rated_criterion before update of competency_id or delete on public.rubric_criteria
  for each row execute function public.guard_rated_criterion();

-- A submission to an assignment with a rubric is graded only with every criterion
-- rated, whatever path grades it (the older direct update included).
create or replace function public.guard_rubric_complete() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _missing int;
begin
  if new.status = 'graded' and old.status is distinct from 'graded' then
    select count(*) into _missing
    from rubric_criteria c
    where c.hub_id = new.hub_id and c.assignment_id = new.assignment_id
      and not exists (select 1 from rubric_ratings r
                      where r.hub_id = c.hub_id and r.criterion_id = c.id and r.submission_id = new.id);
    if _missing > 0 then
      raise exception 'This assignment has a rubric: rate every criterion to grade it' using errcode = '22023';
    end if;
  end if;
  return new;
end $$;
create trigger trg_guard_rubric_complete before update of status on public.assignment_submissions
  for each row execute function public.guard_rubric_complete();

-- -----------------------------------------------------------------------------
-- grade_submission: the one way to grade against a rubric. When the assignment has
-- criteria, every criterion must be rated. Grade, score and feedback are written in
-- the same transaction, so a submission is never graded with half a rubric.
-- p_ratings: [{"criterion_id": uuid, "level": 1-4, "comment": text?}, ...]
-- -----------------------------------------------------------------------------
create or replace function public.grade_submission(
  p_submission_id uuid, p_ratings jsonb, p_score numeric, p_grade text, p_feedback text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _s   assignment_submissions%rowtype;
  _a   assignments%rowtype;
  _n_criteria int;
  _n_rated    int;
begin
  select * into _s from assignment_submissions where hub_id = _hub and id = p_submission_id for update;
  if not found then
    raise exception 'Submission not found' using errcode = 'P0002';
  end if;
  select * into _a from assignments where hub_id = _hub and id = _s.assignment_id;
  if not (has_any_hub_role('{owner,admin}')
          or _a.classroom_id = any (my_permitted_classroom_ids('can_create_assignments'))) then
    raise exception 'You cannot grade this assignment' using errcode = '42501';
  end if;
  if _s.student_id = auth.uid() then
    raise exception 'You cannot grade your own work' using errcode = '42501';
  end if;
  if p_score is not null and (p_score < 0 or (_a.max_score is not null and p_score > _a.max_score)) then
    raise exception 'Score must be between 0 and %', coalesce(_a.max_score::text, 'the maximum') using errcode = '22023';
  end if;

  p_ratings := coalesce(p_ratings, '[]'::jsonb);
  if jsonb_typeof(p_ratings) <> 'array' then
    raise exception 'Ratings must be a list' using errcode = '22023';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) r
             where not exists (select 1 from rubric_criteria c
                               where c.hub_id = _hub and c.assignment_id = _a.id
                                 and c.id = (r->>'criterion_id')::uuid)) then
    raise exception 'A rating is for a criterion of another assignment' using errcode = '22023';
  end if;
  if exists (select 1 from jsonb_array_elements(p_ratings) r
             where (r->>'level') is null or (r->>'level')::int not between 1 and 4) then
    raise exception 'Each rating must be a level from 1 to 4' using errcode = '22023';
  end if;

  select count(*) into _n_criteria from rubric_criteria where hub_id = _hub and assignment_id = _a.id;
  select count(distinct r->>'criterion_id') into _n_rated from jsonb_array_elements(p_ratings) r;
  if _n_rated <> jsonb_array_length(p_ratings) then
    raise exception 'Each criterion can be rated once' using errcode = '22023';
  end if;
  if _n_rated <> _n_criteria then
    raise exception 'Rate every criterion of the rubric (% of %)', _n_rated, _n_criteria using errcode = '22023';
  end if;

  insert into rubric_ratings (hub_id, submission_id, criterion_id, level, comment, rated_by, rated_at)
  select _hub, _s.id, (r->>'criterion_id')::uuid, (r->>'level')::smallint,
         nullif(btrim(r->>'comment'), ''), auth.uid(), now()
  from jsonb_array_elements(p_ratings) r
  on conflict (hub_id, submission_id, criterion_id) do update
    set level = excluded.level, comment = excluded.comment, rated_by = excluded.rated_by, rated_at = excluded.rated_at;

  update assignment_submissions
     set score = p_score, grade = nullif(btrim(p_grade), ''), feedback = nullif(btrim(p_feedback), ''),
         status = 'graded', graded_by = auth.uid(), graded_at = now()
   where hub_id = _hub and id = _s.id;

  return jsonb_build_object('submission_id', _s.id, 'ratings', _n_rated);
end $$;
revoke all on function public.grade_submission(uuid, jsonb, numeric, text, text) from public, anon;
grant execute on function public.grade_submission(uuid, jsonb, numeric, text, text) to authenticated;

-- -----------------------------------------------------------------------------
-- get_competency_profile: one row per active competency of the programme that
-- applies to the learner's track, with the best level shown in graded work and the
-- evidence behind it. Readable by the learner, the owner/admins/managers, and staff
-- of a classroom the learner is in.
-- -----------------------------------------------------------------------------
create or replace function public.get_competency_profile(p_student_id uuid, p_program_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub   uuid := current_hub_id();
  _track text;
begin
  if not (p_student_id = auth.uid()
          or has_any_hub_role('{owner,admin,manager}')
          or exists (select 1 from classroom_students cs
                     where cs.hub_id = _hub and cs.student_id = p_student_id
                       and cs.classroom_id = any (my_staff_classroom_ids()))) then
    raise exception 'You cannot see this learner''s competencies' using errcode = '42501';
  end if;

  select co.track_level into _track
  from cohort_students cst
  join cohorts co on co.hub_id = cst.hub_id and co.id = cst.cohort_id
  where cst.hub_id = _hub and cst.student_id = p_student_id and co.program_id = p_program_id
  order by cst.joined_at desc nulls last
  limit 1;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'competency_id', c.id, 'name', c.name, 'description', c.description, 'track_level', c.track_level,
             'best_level', ev.best_level, 'times_assessed', coalesce(ev.n, 0), 'last_assessed_at', ev.last_at,
             'demonstrated', coalesce(ev.best_level >= 3, false),
             'evidence', coalesce(ev.items, '[]'::jsonb))
           order by c.position, c.name)
    from competencies c
    left join lateral (
      select max(r.level) as best_level, count(*) as n, max(r.rated_at) as last_at,
             jsonb_agg(jsonb_build_object('assignment_id', a.id, 'assignment', a.title, 'criterion', rc.title,
                                          'level', r.level, 'comment', r.comment, 'rated_at', r.rated_at)
                       order by r.rated_at desc) as items
      from rubric_criteria rc
      join rubric_ratings r on r.hub_id = rc.hub_id and r.criterion_id = rc.id
      join assignment_submissions s on s.hub_id = r.hub_id and s.id = r.submission_id
      join assignments a on a.hub_id = s.hub_id and a.id = s.assignment_id
      where rc.hub_id = c.hub_id and rc.competency_id = c.id
        and s.student_id = p_student_id and s.status = 'graded'
    ) ev on true
    where c.hub_id = _hub and c.program_id = p_program_id and c.archived_at is null
      and (c.track_level is null or _track is null or c.track_level = _track)
  ), '[]'::jsonb);
end $$;
revoke all on function public.get_competency_profile(uuid, uuid) from public, anon;
grant execute on function public.get_competency_profile(uuid, uuid) to authenticated;
