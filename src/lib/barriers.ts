export const BARRIER_CATEGORIES = [
  'data_cost', 'connectivity', 'electricity', 'device', 'schedule', 'accessibility', 'keeping_up', 'other',
] as const;
export type BarrierCategory = (typeof BARRIER_CATEGORIES)[number];

export const BARRIER_CATEGORY_LABELS: Record<string, string> = {
  data_cost: 'Cost of data',
  connectivity: 'Poor network or internet',
  electricity: 'Electricity',
  device: 'No suitable device',
  schedule: 'Class times clash with work, school or family',
  accessibility: 'Health, disability or accessibility',
  keeping_up: 'Finding it hard to keep up',
  other: 'Something else',
};

export const BARRIER_IMPACTS = ['some_difficulty', 'missing_some', 'missing_most', 'may_leave'] as const;
export type BarrierImpact = (typeof BARRIER_IMPACTS)[number];

export const BARRIER_IMPACT_LABELS: Record<string, string> = {
  some_difficulty: 'It makes things harder',
  missing_some: 'I miss some classes or work',
  missing_most: 'I miss most classes or work',
  may_leave: 'I may have to leave the programme',
};

export const BARRIER_STATUS_LABELS: Record<string, string> = {
  open: 'Received',
  acknowledged: 'Seen by the team',
  in_progress: 'Being worked on',
  resolved: 'Resolved',
  not_resolved: 'Closed: could not resolve',
  withdrawn: 'Withdrawn',
};
export const BARRIER_STATUS_COLOURS: Record<string, string> = {
  open: 'border-warning/30 bg-warning/10 text-warning',
  acknowledged: 'border-primary/30 bg-primary/10 text-primary',
  in_progress: 'border-primary/30 bg-primary/10 text-primary',
  resolved: 'border-success/30 bg-success/10 text-success',
  not_resolved: 'border-muted-foreground/30 bg-muted text-muted-foreground',
  withdrawn: 'border-muted-foreground/30 bg-muted text-muted-foreground',
};

export const OPEN_BARRIER_STATUSES = ['open', 'acknowledged', 'in_progress'];
export const isBarrierOpen = (status: string) => OPEN_BARRIER_STATUSES.includes(status);
