/** The fixed rubric scale. Level 3 (Competent) or above demonstrates a competency. */
export const RUBRIC_LEVELS = [
  { value: 1, label: 'Not yet', hint: 'Cannot yet do this without substantial help' },
  { value: 2, label: 'Developing', hint: 'Partly done, or done with guidance' },
  { value: 3, label: 'Competent', hint: 'Does this correctly and independently' },
  { value: 4, label: 'Advanced', hint: 'Does this well beyond the expected standard' },
] as const;

export const COMPETENT_LEVEL = 3;

export const LEVEL_COLOURS: Record<number, string> = {
  1: 'border-destructive/30 bg-destructive/10 text-destructive',
  2: 'border-warning/30 bg-warning/10 text-warning',
  3: 'border-success/30 bg-success/10 text-success',
  4: 'border-primary/30 bg-primary/10 text-primary',
};

export function levelLabel(level: number | null | undefined) {
  return RUBRIC_LEVELS.find((l) => l.value === level)?.label ?? 'Not assessed';
}

/**
 * A score in proportion to the rubric: each criterion is worth an equal share and
 * level 4 earns all of it. Only a suggestion; the grader can change it.
 */
export function suggestedScore(levels: number[], maxScore: number | null | undefined): number | null {
  if (!levels.length || maxScore == null) return null;
  const earned = levels.reduce((sum, l) => sum + l, 0);
  return Math.round((earned / (levels.length * 4)) * maxScore * 10) / 10;
}
