import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Loader2 } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import CompetencyFrameworkPanel from '@/components/competency/CompetencyFrameworkPanel';
import { supabase } from '@/lib/supabase';

/**
 * Each programme's competency framework, for training managers, who cannot open the
 * programme pages (fees and pricing live there). The same panel as the programme
 * page's Competencies tab.
 */
export default function CompetenciesPage() {
  const { data: programs = [], isLoading } = useQuery({
    queryKey: ['competency-programs'],
    queryFn: async () => {
      const { data, error } = await supabase.from('programs').select('id, program_name').eq('active', true).order('program_name');
      if (error) throw error;
      return data ?? [];
    },
  });
  const [picked, setPicked] = useState<string | null>(null);
  const programId = picked ?? programs[0]?.id ?? null;

  if (isLoading) return <Loader2 className="h-6 w-6 animate-spin text-primary" />;

  return (
    <div>
      <PageHeader
        title="Competencies"
        description="The applied skills each programme's learners must show. Tutors tie rubric criteria to them, and they can be part of the certificate rule."
      />
      {programs.length === 0 ? (
        <p className="text-muted-foreground">No active programmes yet.</p>
      ) : (
        <>
          <div className="mb-6 w-72">
            <Label htmlFor="comp-program">Programme</Label>
            <Select value={programId ?? undefined} onValueChange={setPicked}>
              <SelectTrigger id="comp-program" className="mt-1.5"><SelectValue /></SelectTrigger>
              <SelectContent>{programs.map((p) => <SelectItem key={p.id} value={p.id}>{p.program_name}</SelectItem>)}</SelectContent>
            </Select>
          </div>
          {programId && <CompetencyFrameworkPanel key={programId} programId={programId} canManage />}
        </>
      )}
    </div>
  );
}
