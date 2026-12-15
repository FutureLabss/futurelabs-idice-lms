import { afterEach, describe, expect, it, vi } from 'vitest';
import { appUrl, hubSlug, resolveHub } from '@/hubs/resolveHub';

describe('resolveHub (single tenant)', () => {
  afterEach(() => vi.unstubAllEnvs());

  it('defaults to the idice hub', () => {
    vi.stubEnv('VITE_HUB_SLUG', undefined as unknown as string);
    expect(hubSlug()).toBe('idice');
    expect(resolveHub()).toEqual({ kind: 'hub', slug: 'idice' });
  });

  it('uses VITE_HUB_SLUG, trimmed and lower-cased', () => {
    vi.stubEnv('VITE_HUB_SLUG', '  Other-Org ');
    expect(resolveHub()).toEqual({ kind: 'hub', slug: 'other-org' });
  });

  it('builds absolute links on this origin', () => {
    expect(appUrl('/certificate/ABC')).toBe(`${window.location.origin}/certificate/ABC`);
    expect(appUrl('student')).toBe(`${window.location.origin}/student`);
    expect(appUrl()).toBe(`${window.location.origin}/`);
  });
});
