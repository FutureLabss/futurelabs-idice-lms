-- Learners could grade themselves.
--
-- "Students manage own submissions" is FOR ALL on student_id = auth.uid(), so a
-- learner could set score, grade, feedback and status = 'graded' on their own row,
-- and so change "assignments passed" and graduation status. RLS cannot restrict
-- columns, so a trigger does: when the caller is the submission's learner, the
-- grading columns are theirs to leave alone, a graded submission is closed, and
-- late or on time is decided here rather than by the browser's clock.
--
-- Staff and admins (any other caller) are unaffected, as are service-role and SQL
-- editor sessions (no auth.uid()).

create or replace function public.guard_learner_submission() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _due timestamptz;
begin
  if auth.uid() is null then
    return coalesce(new, old);
  end if;

  if tg_op = 'DELETE' then
    if old.student_id = auth.uid() and old.status = 'graded' then
      raise exception 'This submission has been graded and can no longer be withdrawn' using errcode = '42501';
    end if;
    return old;
  end if;

  if new.student_id is distinct from auth.uid() then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if old.status = 'graded' then
      raise exception 'This submission has been graded and can no longer be changed' using errcode = '42501';
    end if;
    if new.assignment_id is distinct from old.assignment_id then
      raise exception 'A submission cannot be moved to another assignment' using errcode = '42501';
    end if;
  end if;

  if new.grade is not null or new.score is not null or new.feedback is not null
     or new.graded_by is not null or new.graded_at is not null or new.status = 'graded' then
    raise exception 'Only staff can grade a submission' using errcode = '42501';
  end if;

  select a.due_date into _due from assignments a where a.hub_id = new.hub_id and a.id = new.assignment_id;
  new.submitted_at := now();
  new.status := case when _due is not null and _due < now() then 'late' else 'submitted' end;
  return new;
end $$;

-- Runs after the hub/classroom inheritance triggers ("assignment_submissions_*"
-- sort before "trg_*"), so new.hub_id is set.
create trigger trg_guard_learner_submission
  before insert or update or delete on public.assignment_submissions
  for each row execute function public.guard_learner_submission();
