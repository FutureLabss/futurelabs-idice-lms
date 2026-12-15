import { Link } from 'react-router-dom';
import { Loader2 } from 'lucide-react';
import { usePrivacyNotice } from '@/hooks/usePrivacyNotice';
import { usePublicHub } from '@/hubs/usePublicHub';
import { PrivacyNoticeText } from '@/components/privacy/PrivacyNoticeText';

export default function PrivacyPage() {
  const { data: notice, loading } = usePrivacyNotice();
  const { displayName } = usePublicHub();

  return (
    <div className="min-h-screen bg-background px-4 py-12">
      <div className="mx-auto max-w-2xl">
        <h1 className="text-2xl font-heading font-bold">Privacy notice{displayName ? ` · ${displayName}` : ''}</h1>
        <div className="mt-6 rounded-xl border bg-card p-6">
          {loading ? (
            <Loader2 className="h-6 w-6 animate-spin text-primary" />
          ) : notice ? (
            <PrivacyNoticeText notice={notice} />
          ) : (
            <p className="text-muted-foreground">No privacy notice has been published yet.</p>
          )}
        </div>
        <p className="mt-6 text-sm"><Link to="/login" className="text-primary hover:underline">Back to sign in</Link></p>
      </div>
    </div>
  );
}
