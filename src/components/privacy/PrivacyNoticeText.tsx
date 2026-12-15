import type { PrivacyNotice } from '@/hooks/usePrivacyNotice';
import { useHubFormat } from '@/lib/hubFormat';

export function PrivacyNoticeText({ notice, className = '' }: { notice: PrivacyNotice; className?: string }) {
  const fmt = useHubFormat();
  return (
    <div className={className}>
      <p className="mb-3 text-xs text-muted-foreground">
        Version {notice.version} · published {fmt.date(notice.published_at)}
      </p>
      <div className="whitespace-pre-wrap text-sm leading-relaxed">{notice.body}</div>
    </div>
  );
}
