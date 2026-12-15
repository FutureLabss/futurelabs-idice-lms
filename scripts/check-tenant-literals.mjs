#!/usr/bin/env node
// Fails if a hard-coded money, locale, time zone or brand literal appears in src/ or
// supabase/: those come from hub_settings (Admin → Settings).
// Seed data, tests and this script are exempt.  Usage: node scripts/check-tenant-literals.mjs
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOTS = ['src', 'supabase'];
const EXTS = /\.(ts|tsx|js|jsx|mjs|sql)$/;
const EXEMPT = [
  /^supabase\/seed/,          // seed data may name real hubs
  /^supabase\/tests\//,       // tests use fixed fixture values
  /\.test\.(ts|tsx)$/,
  /^src\/test\//,             // test setup and fixtures
  /^src\/integrations\/supabase\/types\.ts$/,
];

const RULES = [
  { re: /₦/, why: 'currency symbol — use formatMoney()/useHubFormat()' },
  { re: /['"`]en-NG['"`]/, why: 'locale literal — use hub_settings.locale' },
  { re: /['"`]Africa\/Lagos['"`]/, why: 'time zone literal — use hub_settings.time_zone' },
  { re: /FutureLabs/i, why: 'brand of the codebase this was copied from — use hub_settings.branding' },
  { re: /PAYSTACK_SECRET_KEY/, why: 'single Paystack secret — use ctx.secret("paystack_secret_key")' },
  { re: /(superadmin|super_admin)[^\n]{0,40}@[\w.-]+\.\w+/i, why: 'hard-coded superadmin email — use the owner role' },
];

const hits = [];
function walk(dir) {
  let entries;
  try { entries = readdirSync(dir); } catch { return; }
  for (const name of entries) {
    if (name === 'node_modules' || name.startsWith('.')) continue;
    const p = join(dir, name);
    if (statSync(p).isDirectory()) { walk(p); continue; }
    const rel = relative(process.cwd(), p).replaceAll('\\', '/');
    if (!EXTS.test(rel) || EXEMPT.some((r) => r.test(rel))) continue;
    readFileSync(p, 'utf8').split('\n').forEach((line, i) => {
      if (/tenant-literal-ok/.test(line)) return;   // explicit, reviewable escape hatch
      for (const { re, why } of RULES) {
        if (re.test(line)) hits.push(`${rel}:${i + 1}  ${why}\n    ${line.trim().slice(0, 140)}`);
      }
    });
  }
}

ROOTS.forEach(walk);
if (hits.length) {
  console.error(`✖ ${hits.length} single-tenant literal(s) found:\n`);
  console.error(hits.join('\n'));
  console.error('\nMove the value to hub_settings / Vault, or mark a deliberate exception with "tenant-literal-ok".');
  process.exit(1);
}
console.log('✔ no single-tenant literals in src/ or supabase/');
