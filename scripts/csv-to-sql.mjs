#!/usr/bin/env node
// Turns the SQL Editor's CSV export (columns: kind, object_name, ddl) into a .sql file.
// Usage: node csv-to-sql.mjs <export.csv> reference/baseline_raw.sql
import { readFileSync, writeFileSync } from 'node:fs';

const [, , input, output = 'reference/baseline_raw.sql'] = process.argv;
if (!input) { console.error('Usage: node csv-to-sql.mjs <export.csv> [output.sql]'); process.exit(1); }

// RFC 4180 CSV parser: quoted fields may contain commas, quotes ("") and newlines.
function parseCsv(text) {
  const rows = []; let row = []; let field = ''; let q = false;
  text = text.replace(/^﻿/, '');
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) {
      if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (c === '"') q = false;
      else field += c;
    } else if (c === '"') q = true;
    else if (c === ',') { row.push(field); field = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      row.push(field); rows.push(row); row = []; field = '';
    } else field += c;
  }
  if (field !== '' || row.length) { row.push(field); rows.push(row); }
  return rows.filter((r) => r.some((f) => f !== ''));
}

const rows = parseCsv(readFileSync(input, 'utf8'));
const header = rows.shift().map((h) => h.trim().toLowerCase());
const iKind = header.indexOf('kind'), iObj = header.indexOf('object_name'), iDdl = header.indexOf('ddl');
if (iDdl < 0) { console.error(`No "ddl" column. Header was: ${header.join(', ')}`); process.exit(1); }

let last = '';
const out = [`-- Schema reference exported from the SQL Editor on ${new Date().toISOString().slice(0, 10)}.`,
             '-- REFERENCE ONLY: never apply this file or copy it into supabase/migrations.', ''];
const counts = {};
for (const r of rows) {
  const kind = r[iKind] ?? '';
  counts[kind] = (counts[kind] ?? 0) + 1;
  if (kind !== last) { out.push('', `-- ${'='.repeat(70)}`, `-- ${kind.toUpperCase()}`, `-- ${'='.repeat(70)}`); last = kind; }
  out.push(r[iDdl].trimEnd(), '');
}
writeFileSync(output, out.join('\n'));
console.log(`Wrote ${output}`);
for (const [k, n] of Object.entries(counts)) console.log(`  ${String(n).padStart(4)}  ${k}`);
