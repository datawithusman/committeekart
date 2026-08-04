# Supabase Production Audit - 2026-08-04

## Purpose

This report records a read-only audit of the hosted CommitteeKart Supabase
project. It contains counts and configuration findings only. It does not contain
customer names, phone numbers, email addresses, UUIDs, invite tokens, API keys,
database passwords, or row-level exports.

Production was not changed during this audit. The schema snapshot was stored in a
temporary local folder outside the repository and contains no table data.

## Executive summary

**Production is not ready for migrations or a public launch yet.**

The hosted schema exactly matches local migrations `0001` through `0012`, except
for legacy hosted privilege defaults. Supabase's remote migration-history table
is empty because those migrations were previously run manually in SQL Editor.
Direct `db push` would therefore try to replay existing objects and is unsafe.

Two committees contain real financial-tracking records. Their member and
contribution matrices are consistent. One committee has six extra scheduled draw
rows beyond its four-month duration. No completed draws exist, but eight
contribution rows record financial activity. Any repair must preserve those paid
records and must be backed up first.

Local migrations `0015` through `0017` now provide an archived, guarded repair,
least-privilege Data API grants, and RLS plan improvements. A production-like
local fixture reproduces the exact draw defect before testing those migrations.

## Audited environment

| Item | Observed state |
|------|----------------|
| Supabase project | `committeekart` |
| Project reference | `josuxzrioqpufdidtbct` |
| Region | South Asia, Mumbai (`ap-south-1`) |
| Plan/compute | Free organization, Nano compute |
| Project health | Healthy during audit |
| Supabase branches | None |
| Managed backups shown | None |
| GitHub integration | Not connected in Supabase |
| Remote migration history | Empty |
| Local migration baseline | `0001` through `0017` after this change |

The unrelated `hidayah-curriculum` project was inventoried by name only and was
not linked, queried, or changed.

## Schema reconciliation evidence

1. A schema-only dump of hosted `public` was created with Supabase CLI.
2. A disposable local database was reset separately through `0010`, `0012`, and
   the full local migration chain.
3. The hosted object definitions match the local `0012` schema. The only
   `0012` comparison differences are hosted privilege/default-privilege ACLs.
4. The hosted database has five public tables, eight functions, ten RLS policies,
   and RLS enabled on every public table.
5. The hosted schema does not contain the `0013` roster lock column, five new
   launch RPC/helper functions, or its two activity-lock triggers.

This proves that migrations `0001` through `0012` were applied manually, while
`0013` and later migrations remain unapplied.

## Hosted data inventory

Exact counts were obtained through the Data API with a service-role credential
held only in process memory. No secret or row content was written to disk.

| Table | Exact rows |
|-------|-----------:|
| `profiles` | 3 |
| `committees` | 2 |
| `members` | 8 |
| `contributions` | 32 |
| `draws` | 14 |

### Integrity results

| Check | Committee 1 | Committee 2 |
|-------|------------:|------------:|
| Status | Active | Active |
| Declared members | 4 | 4 |
| Duration months | 4 | 4 |
| Actual members | 4 | 4 |
| Expected contribution rows | 16 | 16 |
| Actual contribution rows | 16 | 16 |
| Draw rows | **10** | 4 |
| Distinct draw recipients | 4 | 4 |
| Out-of-range draw rows | **6 scheduled** | 0 |
| Paid contribution rows | 4 | 4 |
| Completed draws | 0 | 0 |

Global checks found:

- zero missing contribution slots;
- zero cross-committee member references;
- zero contribution amount mismatches;
- zero due-date mismatches;
- zero valid draw amount mismatches;
- zero member `draw_month_index` mismatches;
- six out-of-range draws, all scheduled and all in Committee 1.

## Database and API security findings

### Database function lint

Hosted `db lint` reports one error in `public.add_committee_member`:

```text
column reference "member_id" is ambiguous (SQLSTATE 42702)
```

The `0013` implementation replaces this legacy function and uses the named
unique constraint for conflict handling. The production-like local migration
test and existing lifecycle integration test both pass with the replacement.

### Security Advisor

Security Advisor reports 16 warnings because eight legacy `SECURITY DEFINER`
functions are executable by both `anon` and `authenticated`. Some reviewed RPCs
must remain executable to their intended roles, but legacy blanket grants must
not remain.

Migration `0016` now:

- rebuilds all five public-table grants from a least-privilege baseline;
- removes browser-role `TRUNCATE`, `TRIGGER`, `REFERENCES`, and `MAINTAIN` grants;
- revokes inherited execute access from every current helper/RPC;
- grants execute only to the reviewed anonymous or authenticated RPC surface;
- keeps trigger/helper functions private;
- revokes PostgreSQL's global future-function `PUBLIC EXECUTE` default for the
  migration owner;
- prevents future public tables, sequences, and functions from being exposed
  without a reviewed migration.

### Performance Advisor

The current advisor reports:

- one unindexed foreign key (`draws.member_id`);
- RLS init-plan warnings caused by repeated direct `auth.uid()` calls;
- expected multiple-permissive-policy warnings for organizer/member OR access;
- unused-index informational findings on this very small dataset.

Migration `0017` adds `idx_draws_member`, makes the membership helper stable, and
uses `(select auth.uid())` in RLS policies. The index uses a transactional build
because `CREATE INDEX CONCURRENTLY` cannot run inside a Supabase CLI migration;
the audited production table contains only 14 rows, so the lock window is bounded.

## Auth configuration findings

| Setting | Observed state | Launch assessment |
|---------|----------------|-------------------|
| Email/password signup | Enabled | Expected |
| Email confirmation | Disabled by auto-confirm | Not launch-ready |
| Custom SMTP | Not configured | Not launch-ready |
| Minimum password length | 6 | Must match app minimum of 8 |
| Required password characters | None | App already requires a letter and number |
| CAPTCHA | Disabled | Enable before public signup |
| Leaked-password protection | Disabled | Recommended when Pro is enabled |
| Refresh-token rotation | Enabled, 10-second reuse interval | Good |
| TOTP enrollment/verification | Enabled | Good foundation |
| Password-change reauthentication | Disabled | Review before launch |
| Auth security notifications | Disabled | Enable before launch |
| Site URL | Current Vercel production URL | Valid until custom domain exists |
| Redirect allow list | Four project/team-scoped Vercel patterns | Review again with staging/custom domain |

Do not enable email confirmation before custom SMTP is configured and tested. The
built-in provider is intended for evaluation and is limited to two project-wide
emails per hour. Turning confirmation on first could block legitimate signups.

## Local remediation and evidence

| File | Purpose |
|------|---------|
| `supabase/migrations/0015_repair_draw_schedule_invariants.sql` | Validates all committee matrices, archives invalid scheduled draws in a private table, deletes only archived out-of-range rows, and verifies final invariants |
| `supabase/migrations/0016_harden_data_api_privileges.sql` | Rebuilds current and future Data API/function privileges from least privilege |
| `supabase/migrations/0017_optimize_rls_plans.sql` | Adds the missing foreign-key index and optimizes RLS auth lookups |
| `supabase/tests/0015_production_reconciliation.fixture.sql` | Recreates the audited 4-month/10-draw condition in a disposable local database |
| `supabase/tests/0015_production_reconciliation.unsafe.sql` | Proves migration `0015` aborts when any out-of-range draw is no longer scheduled |
| `supabase/tests/0015_production_reconciliation.test.sql` | Verifies archive, repair, paid-record preservation, privileges, default ACLs, and index |
| `scripts/run-e2e-local.mjs` | Resets through `0014`, applies the fixture and `0015`-`0017`, runs SQL lint, integration tests, build, and Playwright |

Verified locally on 2026-08-04:

- unsafe reconciliation abort guard: pass;
- production reconciliation migration test: pass;
- database integration test: pass;
- Next.js production build and TypeScript: pass;
- desktop/mobile Playwright: 4/4 pass;
- ESLint: pass;
- Vitest: 71/71 pass across six files.

## Required staging decision

No isolated hosted staging environment exists. The current organization already
contains two active projects and has no Supabase branches.

**Owner decision recorded 2026-08-05:** remain on the Free plan until real users
arrive. Supabase currently grants two active Free projects across all
organizations where the account is an Owner or Administrator, and both slots are
occupied. Creating another organization does not create another eligible slot.
The temporary release policy is therefore the disposable local/CI Supabase gate
documented in `docs/FREE_STAGING_STRATEGY.md`.

Recommended option:

1. Upgrade the organization to Supabase Pro.
2. Enable Branching for CommitteeKart.
3. Create a persistent `staging` branch with no production data.
4. Apply the full migration chain and synthetic seed data there.
5. Point Vercel Preview only to the staging branch credentials.

Supabase documents a USD 25 Pro plan plus usage-based branch compute. Preview
branch Micro compute currently starts at USD 0.01344 per hour. Confirm current
pricing in the dashboard before enabling billing.

Free hosted fallback, when a legitimate slot becomes available:

1. Create a separate staging project in another eligible organization.
2. Match the Mumbai region and Auth configuration manually.
3. Never reuse the unrelated project as staging.

The unrelated active project must never be reused or paused for CommitteeKart
without separate explicit owner authorization and that project's own backup and
dependency review.

## Production rollout runbook - not yet authorized

The following steps are a reviewed future runbook. Do not run them until staging,
backup, and release approval are complete.

### Phase 1: staging

1. Create the isolated staging environment.
2. Link CLI to staging and verify its project reference before every command.
3. Run `supabase db push --dry-run` against empty staging.
4. Apply migrations `0001` through `0017` to staging.
5. Run the SQL fixture/integration tests and Playwright against staging.
6. Run `db lint`, Security Advisor, and Performance Advisor again.

### Phase 2: production backup

Because the production project is on Free, Supabase recommends regular CLI
logical exports and off-site storage. Before any production write:

1. Create schema and data-only logical dumps outside the repository.
2. Encrypt them immediately at rest.
3. Record SHA-256 hashes and the exact release commit.
4. Restore them into an isolated database and verify row counts.
5. Store the encrypted copy off the development laptop.

The schema-only audit snapshot is not a complete production backup.

### Phase 3: repair migration history

After reconfirming that production still matches `0012`, mark the manually
applied files as applied without rerunning SQL:

```powershell
npx supabase migration repair 0001 0002 0003 0004 0005 0006 0007 0008 0009 0010 0011 0012 --status applied --linked --agent no
npx supabase migration list --linked --agent no
npx supabase db push --linked --dry-run --agent no
```

The dry run must list only `0013` through `0017`. Stop if it lists `0001` through
`0012`, reports drift, or targets a project other than CommitteeKart.

### Phase 4: approved production window

1. Recheck exact table counts and all preflight invariants.
2. Capture the final encrypted backup.
3. Apply migrations before deploying the dependent web commit.
4. Confirm draw rows decrease from 14 to 8 and archive rows equal 6.
5. Confirm all 32 contributions and all 8 paid states remain unchanged.
6. Run invite, organizer, member, outsider, CSV, and auth smoke checks.
7. Rerun database lint and both advisors.
8. Monitor Auth, API, Postgres, and Realtime errors through the release window.

### Rollback boundary

Migration `0015` archives every removed draw row in
`private.draw_schedule_repair_0015`. Restoration must be a separately reviewed
forward migration that verifies the committee has not changed since repair.
Do not paste ad hoc restore SQL into production. Schema/function rollback should
prefer a reviewed forward fix; full data rollback requires the verified backup.

## Owner actions before staging

1. Older duplicate Supabase CLI access token revoked on 2026-08-05.
2. Free-plan decision recorded; hosted staging awaits an available Free slot.
3. Select a production SMTP provider and sender domain.
4. Select CAPTCHA provider credentials, preferably Cloudflare Turnstile.
5. Decide the final production domain before Auth confirmation templates are
   approved.

## Official references

- [Supabase database migrations](https://supabase.com/docs/guides/deployment/database-migrations)
- [Supabase migration repair](https://supabase.com/docs/reference/cli/supabase-db)
- [Supabase database backups](https://supabase.com/docs/guides/platform/backups)
- [Supabase branching](https://supabase.com/docs/guides/deployment/branching)
- [Supabase branching usage](https://supabase.com/docs/guides/platform/manage-your-usage/branching)
- [Supabase production checklist](https://supabase.com/docs/guides/deployment/going-into-prod)
- [Supabase password security](https://supabase.com/docs/guides/auth/password-security)
- [Supabase Auth rate limits](https://supabase.com/docs/guides/auth/rate-limits)
- [Supabase CAPTCHA](https://supabase.com/docs/guides/auth/auth-captcha)
