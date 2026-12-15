import { readFileSync } from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { RESERVED_SUBDOMAINS, resolveHub } from '@/hubs/resolveHub';

const ROOT = 'lms.example.test';

describe('resolveHub', () => {
  it('treats the root domain and www as the root', () => {
    expect(resolveHub(ROOT, ROOT)).toEqual({ kind: 'root' });
    expect(resolveHub(`www.${ROOT}`, ROOT)).toEqual({ kind: 'root' });
    expect(resolveHub(`${ROOT}.`, ROOT)).toEqual({ kind: 'root' });
  });

  it('reads the hub slug from <slug>.<root>, case-insensitively', () => {
    expect(resolveHub(`acme.${ROOT}`, ROOT)).toEqual({ kind: 'hub', slug: 'acme' });
    expect(resolveHub(`Rhema-Hub.${ROOT}`, ROOT)).toEqual({ kind: 'hub', slug: 'rhema-hub' });
  });

  it('never treats a reserved sub-domain as a hub', () => {
    for (const label of RESERVED_SUBDOMAINS.filter((l) => l !== 'www')) {
      expect(resolveHub(`${label}.${ROOT}`, ROOT)).toEqual({ kind: 'unknown' });
    }
  });

  it('rejects other domains, nested labels and malformed slugs', () => {
    expect(resolveHub('evil.example.com', ROOT)).toEqual({ kind: 'unknown' });
    expect(resolveHub(`a.b.${ROOT}`, ROOT)).toEqual({ kind: 'unknown' });
    expect(resolveHub(`-bad.${ROOT}`, ROOT)).toEqual({ kind: 'unknown' });
    expect(resolveHub(`x.${ROOT}`, ROOT)).toEqual({ kind: 'unknown' });   // slugs are 3+ characters
    expect(resolveHub(`notreally${ROOT}`, ROOT)).toEqual({ kind: 'unknown' });
  });

  it('works for local development on <slug>.localhost', () => {
    expect(resolveHub('localhost', 'localhost')).toEqual({ kind: 'root' });
    expect(resolveHub('acme.localhost', 'localhost')).toEqual({ kind: 'hub', slug: 'acme' });
  });
});

describe('RESERVED_SUBDOMAINS', () => {
  it('is identical to the hubs.slug check in the database', () => {
    const sql = readFileSync(
      path.resolve(__dirname, '../../../supabase/migrations/20261110000016_reserved_hub_slugs.sql'), 'utf8');
    const inArray = sql.slice(sql.indexOf('array['), sql.indexOf(']'));
    const dbList = [...inArray.matchAll(/'([a-z0-9-]+)'/g)].map((m) => m[1]);
    expect([...dbList].sort()).toEqual([...RESERVED_SUBDOMAINS].sort());
  });
});
