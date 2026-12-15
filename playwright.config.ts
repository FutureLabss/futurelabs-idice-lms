import { execSync } from 'node:child_process';
import { defineConfig, devices } from '@playwright/test';
import { HUB_A, PORT } from './e2e/global-setup';

// End-to-end tests run against the LOCAL Supabase stack only (`npx supabase start`):
// URLs and keys come from `supabase status`, and anything that is not loopback is refused.
function localStack(): Record<string, string> {
  const out = execSync('npx supabase status -o env', { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
  const env: Record<string, string> = {};
  for (const line of out.split(/\r?\n/)) {
    const m = line.match(/^([A-Z0-9_]+)="?(.*?)"?$/);
    if (m) env[m[1]] = m[2];
  }
  if (!/^http:\/\/(127\.0\.0\.1|localhost):\d+$/.test(env.API_URL ?? '')) {
    throw new Error(`e2e needs the local Supabase stack; got API_URL=${env.API_URL ?? '(none)'}`);
  }
  return env;
}

const stack = localStack();
process.env.E2E_SUPABASE_URL = stack.API_URL;
process.env.E2E_SERVICE_ROLE_KEY = stack.SERVICE_ROLE_KEY;

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,
  reporter: 'html',
  globalSetup: './e2e/global-setup.ts',
  // the dev server compiles each page on first visit; a cold start takes a while
  timeout: 90_000,
  use: {
    baseURL: HUB_A,
    trace: 'on-first-retry',
    navigationTimeout: 60_000,
  },
  projects: [
    { name: 'setup', testMatch: /auth\.setup\.ts/ },
    { name: 'chromium', use: { ...devices['Desktop Chrome'] }, dependencies: ['setup'] },
  ],
  webServer: {
    command: `npx vite --port ${PORT} --strictPort`,
    url: `http://localhost:${PORT}`,
    reuseExistingServer: false,   // never test against a server this run did not start
    env: {
      VITE_SUPABASE_URL: stack.API_URL,
      VITE_SUPABASE_PUBLISHABLE_KEY: stack.ANON_KEY,
      VITE_ROOT_DOMAIN: 'localhost',
      VITE_PLATFORM_NAME: 'LMS (e2e)',
    },
  },
});
