# CommitteeKart Progress

> This is the implementation handoff. Public-launch approval lives in
> `docs/LAUNCH_READINESS.md`; a feature being built does not mean it is verified
> for production.

## Current state

**Stage:** private-beta foundation, public launch not yet approved.

The application is deployed on Vercel and backed by Supabase. The original MVP
features are present. The current hardening branch repairs the highest-risk data
integrity and role/privacy gaps before more growth work is added.

## Completed product foundation

- [x] Next.js 16.3, TypeScript, Tailwind CSS, Supabase Auth/PostgreSQL/RLS
- [x] Landing page, signup/login/logout, protected dashboard, settings
- [x] Committee create/read/edit/delete
- [x] Members, contribution status, draw schedule, dashboard summaries
- [x] Invite link claim flow and joined-committee dashboard
- [x] WhatsApp sharing/reminders and CSV export
- [x] Dark mode and responsive layouts
- [x] Vercel deployment and GitHub Actions lint/type/test/build workflow

## Launch-hardening foundation

- [x] Atomic committee creation through `create_committee_atomic`
- [x] Database invariants for member count, duration, draws, pots, and contributions
- [x] Roster add/remove repair with row locking and history protection
- [x] Valid month-end due dates (including leap years)
- [x] Explicit authenticated table privileges with RLS retained
- [x] Organizer/member role split and privacy-safe member DTOs
- [x] Organizer-only payment, invite, management, delete, and CSV controls
- [x] Safe invite redirect preservation through signup/login
- [x] Server-side auth/form/UUID/payment/deletion validation
- [x] Spreadsheet-formula-safe CSV and header-safe filenames
- [x] Pakistan WhatsApp phone normalization
- [x] CSP and browser security response headers
- [x] 71 unit/regression tests across 6 Vitest files
- [x] Transactional PostgreSQL integration test for migration `0013`
- [x] Read-only production schema/data/Auth/advisor audit with sanitized evidence
- [x] Production schema proven equivalent to migrations `0001` through `0012`
- [x] Guarded archive/repair for six legacy out-of-range scheduled draws
- [x] Least-privilege current/future Data API and RPC grants
- [x] RLS init-plan optimization and missing draw-member index
- [x] Production-like reconciliation fixture and privilege/default-ACL tests
- [x] Local clean-schema migration run through `0017`
- [x] Protected local Supabase + production-build Playwright runner
- [x] Desktop/mobile organizer, invitee, payment, privacy, and redirect E2E journeys
- [x] GitHub Actions E2E job with failure artifacts
- [ ] Staging migration, RLS test, and browser smoke-test evidence
- [ ] Production rollout approval

## Database migration history (17)

| Migration | Purpose |
|---|---|
| 0001 | Initial schema, enums, RLS, profile trigger |
| 0002 | First RLS recursion fix |
| 0003 | Member invite tokens |
| 0004 | Member committee-view policy (superseded) |
| 0005 | Final recursion-safe membership helper/policies |
| 0006 | Public invite lookup RPCs |
| 0007 | Membership claim RPC |
| 0008 | Joined-committees RPC |
| 0009 | Initial member-management RPCs |
| 0010 | Member-management SQL ambiguity fix |
| 0011 | Duration synchronization on roster changes |
| 0012 | Existing committee data repair |
| 0013 | Atomic creation, invariant-safe roster changes, safe DTO RPCs, grants |
| 0014 | Forward-only fix for ambiguous columns in authenticated invite claiming |
| 0015 | Guarded archive and repair for legacy out-of-range scheduled draws |
| 0016 | Least-privilege current/future Data API and RPC grants |
| 0017 | RLS auth init-plan optimization and draw-member foreign-key index |

## Next release priorities

1. Follow `docs/FREE_STAGING_STRATEGY.md`: use the disposable local/CI Supabase
   gate while both account-wide Free project slots are occupied.
2. Keep Vercel Preview disconnected from production data; enable hosted preview
   QA only after a legitimate Free slot or paid staging environment exists.
3. Create, encrypt, restore-test, and store an off-site production logical backup.
4. Reconcile hosted migration history through `0012`, then review a dry run that
   lists only `0013` through `0017`.
5. Configure custom SMTP, email confirmation, password policy, CAPTCHA, and Auth
   notifications before public signup.
6. Expand Playwright/RLS coverage for attacker, deletion, CSV, and failure paths.
7. Implement and verify password reset and invite expiry/rotation.
8. Complete product-scope, PWA, monitoring, accessibility, browser, performance,
   legal, and closed-beta gates.

## Non-negotiable architecture rules

- CommitteeKart tracks money; it does not hold or transfer committee funds.
- `member_count` must always equal `duration_months`.
- Each member gets exactly one draw and one contribution per committee month.
- Roster changes are rejected after a paid/modified contribution or completed draw.
- Members without accounts are valid; invite claiming links one row to one user.
- Member views must not expose other members' phones, tokens, payment methods, or notes.
- Production database migrations run before the dependent web deployment.
- Never store credentials, real phone numbers, or production exports in Git.

## Resume checklist

1. Read `AGENTS.md`, this file, and `docs/LAUNCH_READINESS.md`.
2. Review `git status`, the active branch, and the latest pull request checks.
3. Read the relevant bundled Next.js 16 guide before changing framework behavior.
4. Run lint, TypeScript, Vitest, production build, and `npm run test:e2e`.
5. Record evidence in the pull request; never mark a launch gate from assumption.
