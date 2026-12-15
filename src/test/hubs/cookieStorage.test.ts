import { beforeEach, describe, expect, it } from 'vitest';
import { cookieStorage } from '@/integrations/supabase/cookieStorage';

const clearCookies = () => {
  for (const c of document.cookie.split('; ')) {
    const name = c.split('=')[0];
    if (name) document.cookie = `${name}=; Max-Age=0; Path=/`;
  }
};

describe('cookieStorage (auth session shared across hub hosts)', () => {
  beforeEach(clearCookies);

  it('round-trips a value', () => {
    cookieStorage.setItem('k', '{"access_token":"abc","user":{"email":"a@b.c"}}');
    expect(cookieStorage.getItem('k')).toBe('{"access_token":"abc","user":{"email":"a@b.c"}}');
  });

  it('splits a large session over several cookies, each under the 4 KB limit', () => {
    const big = JSON.stringify({ access_token: 'x'.repeat(5000), note: '"quoted" & encoded €' });
    cookieStorage.setItem('k', big);
    const parts = document.cookie.split('; ').filter((c) => /^k\.\d+=/.test(c));
    expect(parts.length).toBeGreaterThan(1);
    for (const p of parts) expect(p.length).toBeLessThan(4000);
    expect(cookieStorage.getItem('k')).toBe(big);
  });

  it('removes every chunk', () => {
    cookieStorage.setItem('k', 'y'.repeat(9000));
    cookieStorage.removeItem('k');
    expect(cookieStorage.getItem('k')).toBeNull();
    expect(document.cookie.split('; ').filter((c) => c.startsWith('k.'))).toEqual([]);
  });

  it('returns nothing when a chunk is missing', () => {
    cookieStorage.setItem('k', 'z'.repeat(9000));
    document.cookie = 'k.1=; Max-Age=0; Path=/';
    expect(cookieStorage.getItem('k')).toBeNull();
  });
});
