import { useState } from 'react';
import { useAuth } from '@/hooks/useAuth';
import { useMyPrivacyConsent, usePrivacyNotice } from '@/hooks/usePrivacyNotice';
import { PrivacyNoticeText } from './PrivacyNoticeText';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';

/**
 * A learner whose enrolment has no consent to the current notice (enrolled by
 * staff, or the notice changed) must accept it before using the app. In a
 * "Preview as student" session the database refuses consent, so we only say so.
 */
export function PrivacyConsentGate() {
  const { user } = useAuth();
  const { data: status, accept } = useMyPrivacyConsent(Boolean(user));
  const { data: notice } = usePrivacyNotice();
  const [agreed, setAgreed] = useState(false);
  const [previewDismissed, setPreviewDismissed] = useState(false);

  if (!status?.required || !notice || notice.version !== status.current_version) return null;
  if (status.preview && previewDismissed) return null;

  return (
    <Dialog open onOpenChange={() => status.preview && setPreviewDismissed(true)}>
      <DialogContent
        className="max-w-2xl max-h-[90vh] flex flex-col [&>button]:hidden"
        onEscapeKeyDown={(e) => { if (!status.preview) e.preventDefault(); }}
        onInteractOutside={(e) => e.preventDefault()}
      >
        <DialogHeader>
          <DialogTitle>{status.current_version > 1 ? 'Our privacy notice has changed' : 'Privacy notice'}</DialogTitle>
          <DialogDescription>Please read how we use your personal data before you continue.</DialogDescription>
        </DialogHeader>
        <PrivacyNoticeText notice={notice} className="min-h-0 flex-1 overflow-y-auto rounded-md border p-4" />
        {status.preview ? (
          <div className="space-y-3">
            <p className="text-sm text-muted-foreground">
              You are previewing as this learner. They will be asked to accept this notice when they sign in;
              consent cannot be given on their behalf.
            </p>
            <Button variant="outline" onClick={() => setPreviewDismissed(true)}>Continue preview</Button>
          </div>
        ) : (
          <div className="space-y-3">
            <label className="flex items-start gap-2 text-sm">
              <Checkbox checked={agreed} onCheckedChange={(v) => setAgreed(v === true)} className="mt-0.5" aria-label="I agree to the privacy notice" />
              <span>I have read this notice and agree to my data being used as it describes. If I am under 18, my parent or guardian agrees too.</span>
            </label>
            <Button disabled={!agreed || accept.isPending} onClick={() => accept.mutate(notice.version)}>
              {accept.isPending ? 'Saving…' : 'Agree and continue'}
            </Button>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
