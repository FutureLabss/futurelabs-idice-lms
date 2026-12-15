// "Before you start": the four demographic questions and the six town hall questions.
// The values must match the check constraints in migration 20261211000020.

export interface IntakeAnswers {
  gender: string | null;
  age_group: string | null;
  state: string | null;
  disability: string | null;
  disability_support: string | null;
  disability_consent: boolean;
  main_device: string | null;
  internet_access: string | null;
  weekly_data_spend: string | null;
  evening_power: string | null;
  class_times: string[];
  other_barriers: string | null;
}

export const EMPTY_INTAKE: IntakeAnswers = {
  gender: null, age_group: null, state: null, disability: null, disability_support: null, disability_consent: false,
  main_device: null, internet_access: null, weekly_data_spend: null, evening_power: null, class_times: [], other_barriers: null,
};

export const NIGERIAN_STATES = [
  'Abia', 'Adamawa', 'Akwa Ibom', 'Anambra', 'Bauchi', 'Bayelsa', 'Benue', 'Borno', 'Cross River', 'Delta',
  'Ebonyi', 'Edo', 'Ekiti', 'Enugu', 'FCT', 'Gombe', 'Imo', 'Jigawa', 'Kaduna', 'Kano', 'Katsina', 'Kebbi',
  'Kogi', 'Kwara', 'Lagos', 'Nasarawa', 'Niger', 'Ogun', 'Ondo', 'Osun', 'Oyo', 'Plateau', 'Rivers', 'Sokoto',
  'Taraba', 'Yobe', 'Zamfara',
];

type Options = [string, string][];

/** Data spend bands are amounts; their labels are formatted with the hub's currency. */
export function dataSpendOptions(money: (n: number) => string): Options {
  return [
    ['under_500', `Less than ${money(500)}`],
    ['500_1000', `${money(500)} to ${money(1000)}`],
    ['1000_2000', `${money(1000)} to ${money(2000)}`],
    ['2000_5000', `${money(2000)} to ${money(5000)}`],
    ['over_5000', `More than ${money(5000)}`],
    ['not_sure', 'Not sure'],
  ];
}

export const INTAKE_OPTIONS: Record<string, Options> = {
  gender: [['female', 'Female'], ['male', 'Male'], ['prefer_not_to_say', 'Prefer not to say']],
  age_group: [
    ['under_18', 'Under 18'], ['18_24', '18 to 24'], ['25_35', '25 to 35'], ['36_45', '36 to 45'],
    ['over_45', 'Over 45'], ['prefer_not_to_say', 'Prefer not to say'],
  ],
  state: [
    ...NIGERIAN_STATES.map((s): [string, string] => [s, s === 'FCT' ? 'FCT (Abuja)' : s]),
    ['outside_nigeria', 'Outside Nigeria'], ['prefer_not_to_say', 'Prefer not to say'],
  ],
  disability: [['yes', 'Yes'], ['no', 'No'], ['prefer_not_to_say', 'Prefer not to say']],
  main_device: [
    ['smartphone', 'A smartphone'], ['laptop', 'A laptop or desktop computer'], ['tablet', 'A tablet'],
    ['shared', 'A device I share with others'], ['none', 'I don\'t have a device'],
  ],
  internet_access: [
    ['mobile_data', 'Mobile data on my phone'], ['home_wifi', 'Wi-Fi at home'], ['work_or_school', 'At work or school'],
    ['public', 'A cafe, hub or public Wi-Fi'], ['none', 'I don\'t have reliable internet'],
  ],
  evening_power: [
    ['none', 'None'], ['under_2', 'Less than 2 hours'], ['2_to_3', '2 to 3 hours'],
    ['all_evening', 'All evening'], ['not_sure', 'It varies too much to say'],
  ],
  class_times: [
    ['weekday_morning', 'Weekday mornings'], ['weekday_afternoon', 'Weekday afternoons'],
    ['weekday_evening', 'Weekday evenings'], ['saturday', 'Saturdays'], ['sunday', 'Sundays'],
  ],
};

export const INTAKE_QUESTIONS: Record<string, string> = {
  gender: 'Gender',
  age_group: 'Age',
  state: 'State you live in',
  disability: 'Disability or health condition that affects how you take part',
  main_device: 'Main device for classes',
  internet_access: 'Main way of getting online',
  weekly_data_spend: 'Spent on data in a typical week',
  evening_power: 'Electricity on a typical evening (6pm to 10pm)',
  class_times: 'Class times that work',
};

export const NOT_ANSWERED = 'not_answered';

export function optionLabel(field: string, value: string, money: (n: number) => string): string {
  if (value === NOT_ANSWERED) return 'Not answered';
  const opts = field === 'weekly_data_spend' ? dataSpendOptions(money) : INTAKE_OPTIONS[field] ?? [];
  return opts.find(([v]) => v === value)?.[1] ?? value;
}

/**
 * Answers that suggest the learner will struggle to take part, mapped to the barrier
 * category to offer. The learner decides whether to report; nothing is filed for them.
 */
export function suggestedBarriers(a: IntakeAnswers): { category: string; reason: string }[] {
  const out: { category: string; reason: string }[] = [];
  if (a.main_device === 'none' || a.main_device === 'shared') {
    out.push({ category: 'device', reason: a.main_device === 'none' ? 'You don\'t have a device' : 'You share a device' });
  }
  if (a.internet_access === 'none') out.push({ category: 'connectivity', reason: 'You don\'t have reliable internet' });
  if (a.evening_power === 'none') out.push({ category: 'electricity', reason: 'You have no electricity in the evenings' });
  if (a.disability === 'yes' && a.disability_support) out.push({ category: 'accessibility', reason: 'You asked for support' });
  return out;
}

/** Answers as the database row holds them, for the form. */
export function answersFromRow(row: Partial<Record<keyof IntakeAnswers | 'disability_consent_at', unknown>> | null): IntakeAnswers {
  if (!row) return EMPTY_INTAKE;
  const s = (k: keyof IntakeAnswers) => (row[k] as string | null | undefined) ?? null;
  return {
    gender: s('gender'), age_group: s('age_group'), state: s('state'), disability: s('disability'),
    disability_support: s('disability_support'), disability_consent: Boolean(row.disability_consent_at),
    main_device: s('main_device'), internet_access: s('internet_access'), weekly_data_spend: s('weekly_data_spend'),
    evening_power: s('evening_power'), class_times: (row.class_times as string[] | undefined) ?? [],
    other_barriers: s('other_barriers'),
  };
}

export interface IntakeCount { field: string; value: string; n: number | null }
/** get_intake_report: counts only; n is null where a group is hidden. */
export interface IntakeReport { learners: number; counts: IntakeCount[] }

/** Every option of a question with its count: an option nobody chose is 0; null = suppressed. */
export function countsFor(field: string, counts: IntakeCount[], money: (n: number) => string, withNotAnswered = true) {
  const opts = field === 'weekly_data_spend' ? dataSpendOptions(money) : INTAKE_OPTIONS[field] ?? [];
  const values = [...opts.map(([v]) => v), ...(withNotAnswered && field !== 'class_times' ? [NOT_ANSWERED] : [])];
  return values.map((value) => {
    const hit = counts.find((c) => c.field === field && c.value === value);
    return { value, label: optionLabel(field, value, money), n: hit ? hit.n : 0 };
  });
}

export const INTAKE_FIELDS = [
  'gender', 'age_group', 'state', 'disability', 'main_device', 'internet_access', 'weekly_data_spend', 'evening_power', 'class_times',
] as const;
export const DEMOGRAPHIC_FIELDS = ['gender', 'age_group', 'state', 'disability'] as const;
export const SURVEY_FIELDS = ['main_device', 'internet_access', 'weekly_data_spend', 'evening_power', 'class_times'] as const;
