# CommitteeKart

CommitteeKart is a digital committee (ROSCA) tracker for Pakistan. Organizers
record members, monthly contributions, and draw schedules while members receive
a transparent read-only view of their own payments and committee progress.

> Track, don't hold: CommitteeKart does not receive, store, or transfer committee
> funds. Cash, bank, JazzCash, and Easypaisa payments happen outside the app.

## Release status

**Private-beta foundation; not approved for public launch yet.**

The web application is already connected to GitHub, Vercel, and Supabase. Core
organizer and member flows exist, but public launch remains gated by staging
verification, password recovery, broader attacker/RLS coverage, operations,
legal review, PWA completion, and real Pakistan-market beta feedback. See
[Launch Readiness](docs/LAUNCH_READINESS.md) for the release source of truth.

## Implemented

- Supabase email/password authentication and protected routes
- Atomic committee creation with database-enforced schedule invariants
- Lottery and fixed draw schedules (auction is not launch-ready)
- Contribution tracking with organizer-only mutations
- Member invitations, profile claiming, and joined-committee dashboard
- Role-safe committee page: organizer controls vs member read-only data
- Safe member add/remove before financial activity starts
- WhatsApp reminders with Pakistan phone normalization
- Organizer-only, spreadsheet-safe CSV export
- Profile settings, dark mode, responsive UI, manifest, and Vercel deployment
- Security response headers and Supabase RLS/privilege controls
- 71 Vitest tests and a transactional PostgreSQL integration test
- Playwright launch journeys on desktop/mobile Chromium with GitHub Actions CI

## Technology

| Layer | Technology |
|---|---|
| Web | Next.js 16.3 App Router, React 19, TypeScript |
| UI | Tailwind CSS 4 |
| Data/Auth | Supabase PostgreSQL, Auth, RLS, RPCs |
| Hosting | Vercel |
| Tests | Vitest, local Supabase/PostgreSQL, Playwright |

## Local development

### Prerequisites

- Node.js 24.x (matches Vercel and GitHub Actions)
- npm
- Docker Desktop for local database and browser-flow verification

### Web app

```bash
git clone https://github.com/datawithusman/committeekart.git
cd committeekart
npm ci
```

Copy `.env.local.example` to `.env.local` and provide a Supabase project URL and
publishable key. Never commit `.env.local`, service-role keys, access tokens, or
real customer data.

```bash
npm run dev
```

Open `http://localhost:3000`.

### Database

All migration files in `supabase/migrations/` are required and must be applied in
filename order. Do not run only `0001` against a new project.

For a disposable local Supabase database:

```bash
npx supabase start
npx supabase db reset
```

For a linked non-production project, review the migration diff before running:

```bash
npx supabase link --project-ref YOUR_PROJECT_REF
npx supabase db push --dry-run
npx supabase db push
```

Production rollout requires a backup, staging migration/test run, approval, and
the migration-before-web sequence in the
[Deployment Guide](docs/DEPLOYMENT_GUIDE.md).
While the account's two Free Supabase project slots are occupied, follow the
[zero-cost staging strategy](docs/FREE_STAGING_STRATEGY.md); Vercel Preview must
not be connected to production data.

## Verification

```bash
npm run lint
npx tsc --noEmit
npm test
npm run build
npx playwright install chromium
npm run test:e2e
```

The database regression script is `supabase/tests/0013_launch_hardening_foundation.test.sql`.
`npm run test:e2e` starts a disposable minimal Supabase stack, applies all
migrations, runs that transactional database test, builds the production app,
and runs Playwright in desktop and Pixel 7 Chromium projects. It stops and
removes its stack in a `finally` cleanup. To protect developer data, the command
refuses to run if the repository's local Supabase stack is already active.

## Repository map

```text
committeekart/
|-- docs/                  Product, architecture, test, and operations docs
|-- e2e/                   Playwright page objects and launch journeys
|-- specs/                 Change-specific requirements and design records
|-- src/app/               Next.js routes, Server Components, and actions
|-- src/components/        Shared and feature UI components
|-- src/lib/               Domain helpers, Supabase clients, and unit tests
|-- supabase/migrations/   Ordered production database migrations
|-- supabase/tests/        PostgreSQL integration tests
|-- scripts/               Protected local test orchestration
|-- playwright.config.ts   Desktop/mobile browser test configuration
|-- proxy.ts               Session refresh and route protection
`-- .github/workflows/     Pull-request quality checks
```

## Documentation

- [Launch Readiness](docs/LAUNCH_READINESS.md) — public-launch gates and evidence
- [Progress](docs/PROGRESS.md) — current implementation state and next priorities
- [Architecture](docs/ARCHITECTURE.md) — system design and security boundaries
- [Database Design](docs/DATABASE_DESIGN.md) — schema, RLS, RPCs, and invariants
- [API Documentation](docs/API_DOCUMENTATION.md) — Server Actions and data access
- [Test Plan](docs/TEST_PLAN.md) — automated/manual coverage and remaining gaps
- [Deployment Guide](docs/DEPLOYMENT_GUIDE.md) — safe environment promotion
- [Foundation Design](specs/launch_hardening_foundation_design.md) — current change

## Contribution and release discipline

Use a feature branch and pull request. Conventional commit prefixes are used:
`feat:`, `fix:`, `docs:`, `test:`, `refactor:`, and `chore:`. A passing build does
not authorize production deployment; database, security, QA, and product gates
must also have recorded evidence.

## License

MIT. See [LICENSE](LICENSE).
