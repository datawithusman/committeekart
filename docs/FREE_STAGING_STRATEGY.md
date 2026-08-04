# CommitteeKart Zero-Cost Staging Strategy

**Decision date:** 2026-08-05

**Status:** active temporary release policy

**Production deployment:** not authorized

## Decision

CommitteeKart will remain on the Supabase Free plan until real usage justifies a
paid plan. A persistent hosted staging project cannot currently be created: the
account's two active Free project slots are occupied by the CommitteeKart
production project and an unrelated project. The Free limit applies across all
organizations where the account is an Owner or Administrator.

Free projects can be automatically paused after a week of low activity. This is
acceptable for development and a tightly controlled private beta, but it is an
availability risk that must be reconsidered before approving a public launch.

The unrelated project must never be repurposed, inspected, paused, or modified
for CommitteeKart without a separate explicit owner decision.

Until a hosted slot becomes available, the release gate uses an ephemeral local
and CI Supabase environment. This is a real PostgreSQL/Supabase migration and
browser-test environment, but it is not a complete replacement for hosted
staging.

## Environment boundaries

| Environment | Backend | Allowed use | Prohibited use |
|-------------|---------|-------------|----------------|
| Local development | Disposable local Supabase | Coding and developer tests with synthetic data | Real customer data |
| GitHub CI staging | Fresh disposable local Supabase per E2E job | Full migration chain, SQL tests, lint, production build, Playwright | Hosted credentials or production data |
| Vercel Preview | No hosted staging backend yet | Build/UI review only | Signup, login, data mutation, or production-connected QA |
| Production | CommitteeKart Supabase production | Existing live behavior only | Unapproved migrations or test traffic |

Vercel Preview variables must not contain production Supabase credentials. When
a hosted staging project exists, set Preview-scoped values to that project's URL
and publishable key, then create a fresh preview deployment. `NEXT_PUBLIC_`
values are embedded during the Next.js build, so changing them does not repair an
already-built deployment.

## Automated zero-cost gate

Every pull request must pass both GitHub jobs:

1. `ci`: install, lint, TypeScript, unit tests, and production build.
2. `e2e`: start a fresh disposable Supabase stack, verify the unsafe legacy-data
   guard, apply migrations through `0017`, run database regression tests and
   function lint, build the production app against local public credentials, and
   run desktop/mobile Playwright journeys.

The same full gate is available locally:

```powershell
npm ci
npm run lint
npx tsc --noEmit
npm test
npm run test:e2e
```

Expected result: every command exits with code `0`. The E2E runner must stop and
remove its disposable stack even when a test fails. It refuses to start if the
repository's normal local Supabase stack is already active.

## What this strategy does not prove

The zero-cost gate does not verify:

- hosted Supabase Auth email delivery, SMTP, CAPTCHA, or rate limits;
- hosted Realtime behavior and regional network latency;
- hosted Security Advisor and Performance Advisor after migration;
- Vercel Preview-to-Supabase integration;
- production backup restoration or production migration execution.

These remain launch blockers. A passing CI run is not production approval.

## Obtaining hosted staging later

### Free hosted staging

This becomes possible only when one active Free slot is legitimately available.
If the owner decides that the unrelated project may be paused, first complete
that project's own dependency and backup review. Pausing it is outside the
CommitteeKart scope and requires explicit authorization. Once a slot is free:

1. Create `committeekart-staging` in Mumbai (`ap-south-1`).
2. Apply migrations `0001` through `0017` to the empty project.
3. Load synthetic staging data only.
4. Configure staging Auth URLs without copying production users.
5. Set Vercel Preview variables to the staging URL and publishable key.
6. Redeploy the pull request and execute hosted smoke, RLS, Auth, Security
   Advisor, and Performance Advisor checks.

### Paid hosted staging

After launch traction, move to Supabase Pro Branching or another explicitly
approved isolated hosted environment. Reconfirm pricing and limits before
enabling billing.

## Production promotion and rollback

Production remains gated until all of the following are recorded:

1. Full local/CI gate passes for the exact commit.
2. A hosted staging run passes, or the owner explicitly accepts the documented
   residual hosted-environment risk for a private beta only.
3. An encrypted production logical backup is created and restore-tested.
4. Hosted migration history is repaired through `0012` and a dry run lists only
   `0013` through `0017`.
5. A deployment window and rollback owner are confirmed.

For a failed web release, restore the last known-good Vercel production
deployment. For database changes, prefer a reviewed forward-fix migration;
restore data only from a verified backup. Never improvise destructive SQL in
production.

## Official references

- [Supabase Free plan limits](https://supabase.com/docs/guides/platform/billing-on-supabase)
- [Supabase project pausing](https://supabase.com/docs/guides/platform/free-project-pausing)
- [Supabase backups](https://supabase.com/docs/guides/platform/backups)
- [Vercel environment variables](https://vercel.com/docs/environment-variables)
- [Vercel environments](https://vercel.com/docs/deployments/environments)
