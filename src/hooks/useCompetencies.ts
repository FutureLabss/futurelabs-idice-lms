import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { supabase } from '@/lib/supabase';
import { untypedRpc } from '@/lib/untypedRpc';

export interface Competency {
  id: string;
  program_id: string;
  name: string;
  description: string | null;
  track_level: string | null;
  position: number;
  archived_at: string | null;
}
export type CompetencyInput = Pick<Competency, 'name' | 'description' | 'track_level'>;

export interface RubricCriterion {
  id: string;
  assignment_id: string;
  competency_id: string | null;
  title: string;
  description: string | null;
  position: number;
}
export type CriterionInput = Pick<RubricCriterion, 'title' | 'description' | 'competency_id'>;

export interface RubricRating {
  id: string;
  submission_id: string;
  criterion_id: string;
  level: number;
  comment: string | null;
}

export interface ProfileEvidence {
  assignment_id: string;
  assignment: string;
  criterion: string;
  level: number;
  comment: string | null;
  rated_at: string;
}
export interface CompetencyProfileRow {
  competency_id: string;
  name: string;
  description: string | null;
  track_level: string | null;
  best_level: number | null;
  times_assessed: number;
  last_assessed_at: string | null;
  demonstrated: boolean;
  evidence: ProfileEvidence[];
}

export interface GradeInput {
  submissionId: string;
  ratings: { criterion_id: string; level: number; comment?: string | null }[];
  score: number | null;
  grade: string;
  feedback: string;
}

const onError = (e: Error) =>
  toast.error(e.message.includes('competencies_name_idx') ? 'This programme already has a competency with that name' : e.message);

/** A programme's competency framework, archived ones included (the UI filters). */
export function useCompetencies(programId: string | null | undefined) {
  const queryClient = useQueryClient();
  const key = ['competencies', programId];
  const query = useQuery({
    queryKey: key,
    queryFn: async (): Promise<Competency[]> => {
      const { data, error } = await supabase
        .from('competencies')
        .select('id, program_id, name, description, track_level, position, archived_at')
        .eq('program_id', programId!)
        .order('position')
        .order('name');
      if (error) throw error;
      return data ?? [];
    },
    enabled: Boolean(programId),
    staleTime: 60_000,
  });
  const invalidate = () => queryClient.invalidateQueries({ queryKey: key });

  const save = useMutation({
    mutationFn: async ({ id, input }: { id?: string; input: CompetencyInput }) => {
      const payload = { ...input, name: input.name.trim(), description: input.description?.trim() || null };
      const { error } = id
        ? await supabase.from('competencies').update(payload).eq('id', id)
        : await supabase.from('competencies').insert({
            ...payload, program_id: programId!, position: (query.data?.length ?? 0) + 1,
          });
      if (error) throw error;
    },
    onSuccess: (_d, { id }) => { toast.success(id ? 'Competency updated' : 'Competency added'); invalidate(); },
    onError,
  });

  const setArchived = useMutation({
    mutationFn: async ({ id, archived }: { id: string; archived: boolean }) => {
      const { error } = await supabase.from('competencies')
        .update({ archived_at: archived ? new Date().toISOString() : null }).eq('id', id);
      if (error) throw error;
    },
    onSuccess: (_d, { archived }) => { toast.success(archived ? 'Competency archived' : 'Competency restored'); invalidate(); },
    onError,
  });

  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, save, setArchived };
}

/** An assignment's rubric. */
export function useRubric(assignmentId: string | null | undefined) {
  const queryClient = useQueryClient();
  const key = ['rubric', assignmentId];
  const query = useQuery({
    queryKey: key,
    queryFn: async (): Promise<RubricCriterion[]> => {
      const { data, error } = await supabase
        .from('rubric_criteria')
        .select('id, assignment_id, competency_id, title, description, position')
        .eq('assignment_id', assignmentId!)
        .order('position')
        .order('created_at');
      if (error) throw error;
      return data ?? [];
    },
    enabled: Boolean(assignmentId),
  });
  const invalidate = () => queryClient.invalidateQueries({ queryKey: key });

  const save = useMutation({
    mutationFn: async ({ id, input }: { id?: string; input: CriterionInput }) => {
      const payload = { ...input, title: input.title.trim(), description: input.description?.trim() || null };
      const { error } = id
        ? await supabase.from('rubric_criteria').update(payload).eq('id', id)
        : await supabase.from('rubric_criteria').insert({
            ...payload, assignment_id: assignmentId!, position: (query.data?.length ?? 0) + 1,
          });
      if (error) throw error;
    },
    onSuccess: (_d, { id }) => { toast.success(id ? 'Criterion updated' : 'Criterion added'); invalidate(); },
    onError,
  });

  const remove = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase.from('rubric_criteria').delete().eq('id', id);
      if (error) throw error;
    },
    onSuccess: () => { toast.success('Criterion removed'); invalidate(); },
    onError,
  });

  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, save, remove };
}

/** Rubric criteria for several assignments at once, grouped by assignment. */
export function useRubricsFor(assignmentIds: string[]) {
  const sorted = [...assignmentIds].sort();
  const query = useQuery({
    queryKey: ['rubrics-for', sorted],
    queryFn: async (): Promise<Map<string, RubricCriterion[]>> => {
      const { data, error } = await supabase
        .from('rubric_criteria')
        .select('id, assignment_id, competency_id, title, description, position')
        .in('assignment_id', sorted)
        .order('position')
        .order('created_at');
      if (error) throw error;
      const byAssignment = new Map<string, RubricCriterion[]>();
      for (const c of data ?? []) byAssignment.set(c.assignment_id, [...(byAssignment.get(c.assignment_id) ?? []), c]);
      return byAssignment;
    },
    enabled: sorted.length > 0,
  });
  return { data: query.data ?? new Map<string, RubricCriterion[]>(), loading: query.isLoading, error: query.error };
}

/** Ratings the caller may read for the given submissions (staff: all; learner: their graded work). */
export function useRubricRatings(submissionIds: string[]) {
  const sorted = [...submissionIds].sort();
  const query = useQuery({
    queryKey: ['rubric-ratings', sorted],
    queryFn: async (): Promise<RubricRating[]> => {
      const { data, error } = await supabase
        .from('rubric_ratings')
        .select('id, submission_id, criterion_id, level, comment')
        .in('submission_id', sorted);
      if (error) throw error;
      return data ?? [];
    },
    enabled: sorted.length > 0,
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch };
}

/** Grades a submission, with its rubric ratings when the assignment has a rubric. */
export function useGradeSubmission(assignmentId: string) {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: async ({ submissionId, ratings, score, grade, feedback }: GradeInput) => {
      const { error } = await untypedRpc('grade_submission', {
        p_submission_id: submissionId, p_ratings: ratings, p_score: score, p_grade: grade, p_feedback: feedback,
      });
      if (error) throw new Error(error.message);
    },
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['submissions', assignmentId] });
      queryClient.invalidateQueries({ queryKey: ['rubric-ratings'] });
    },
  });
}

export function useCompetencyProfile(studentId: string | null | undefined, programId: string | null | undefined) {
  const query = useQuery({
    queryKey: ['competency-profile', studentId, programId],
    queryFn: async (): Promise<CompetencyProfileRow[]> => {
      const { data, error } = await untypedRpc('get_competency_profile', { p_student_id: studentId, p_program_id: programId });
      if (error) throw new Error(error.message);
      return (data as CompetencyProfileRow[]) ?? [];
    },
    enabled: Boolean(studentId && programId),
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch };
}
