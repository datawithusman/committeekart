# CommitteeKart Launch Readiness

## Purpose

This document is the production-readiness source of truth for launching
CommitteeKart in Pakistan. It separates code that exists from behavior that has
been verified in staging and production.

The previous phase tracker records development history, but a checked feature is
not automatically launch-ready. Launch readiness requires automated tests,
authorization review, migration verification, operational controls, legal review,
and real-user validation.

## Current assessment

**Status: Private beta foundation, not public-launch ready.**

The application builds successfully and the local launch-hardening foundation now
protects committee creation/roster invariants, member privacy boundaries, auth
redirects, CSV/phone edge cases, legacy draw reconciliation, and least-privilege
database grants. A read-only hosted audit has also established the exact
production baseline through migration `0012`. It is still not public-launch
ready: isolated staging, verified backup/restore, Auth hardening, recovery/abuse
flows, broader E2E/RLS coverage, product-scope decisions, PWA completion,
production operations, legal review, and real-user validation remain open.

## Release gates

### Gate 1: Financial record integrity

- [ ] Committee creation is atomic.
- [ ] Member add/remove preserves every committee invariant.
- [ ] Roster changes lock after financial activity begins.
- [ ] Draw amounts always match the current pot.
- [ ] Month-end due dates are correct.
- [ ] Database integration tests pass on staging.

### Gate 2: Authentication, authorization, and privacy

- [ ] Signup and login return invitees to the invite flow safely.
- [ ] Every Server Action and Route Handler performs its own authorization check.
- [ ] Organizer-only UI is hidden from members.
- [ ] Members see only their own payment details.
- [ ] CSV export is protected and spreadsheet-formula safe.
- [ ] Password reset is implemented and verified.
- [ ] Invite token expiry/rotation policy is implemented.
- [ ] Abuse controls and rate limits are defined.

### Gate 3: Product completeness

- [ ] Fixed draw ordering is explicitly configurable.
- [ ] Auction behavior is either fully implemented or removed from launch scope.
- [ ] Paid, pending, late, and skipped workflows match the approved product scope.
- [ ] Payment method and note editing are complete.
- [ ] Member contribution history and committee progress are complete.
- [ ] Plan limits and pricing copy are consistent and enforced, or removed.
- [ ] Empty, loading, error, and offline states are verified on mobile.

### Gate 4: Quality engineering

- [ ] Unit coverage includes all domain helpers and validation.
- [ ] Supabase/RLS integration tests cover organizer, member, and attacker roles.
- [ ] Playwright covers all critical organizer/member journeys.
- [ ] Accessibility audit meets WCAG 2.1 AA for launch paths.
- [ ] Cross-browser testing covers current Chrome, Safari, Firefox, and Edge.
- [ ] Performance budgets are measured on representative mobile devices.
- [ ] No unresolved critical or high-severity defects remain.

### Gate 5: Operations and deployment

- [ ] Development, staging, and production Supabase projects are isolated.
- [ ] Migrations are reproducible and verified in order.
- [ ] Production backup and restore are tested.
- [ ] Error monitoring and product analytics are configured with privacy controls.
- [ ] Uptime checks and incident contacts are configured.
- [ ] Free-plan inactivity pausing risk is removed or explicitly accepted for the
      approved private-beta scope; public-launch availability is reviewed again.
- [ ] Vercel preview and production environment variables are verified.
- [ ] Rollback and incident-response runbooks are tested.
- [ ] PWA icons, service worker strategy, and install behavior are verified.

### Gate 6: Pakistan market readiness

- [ ] Pakistani phone formats and WhatsApp links are verified.
- [ ] PKR formatting and local date/time behavior are verified.
- [ ] Roman Urdu copy is reviewed by target users.
- [ ] Privacy Policy and Terms of Service are published.
- [ ] A legal advisor reviews the tracking-only regulatory position.
- [ ] Data export and account deletion requests are supported.
- [ ] Closed beta feedback is collected from real organizers and members.
- [ ] Support, feedback, and abuse-reporting channels are available.

## Product decisions that must remain explicit

1. **Track, Don't Hold:** CommitteeKart does not receive, store, or transfer
   committee funds. Subscription billing for the software is separate from
   processing committee contributions.
2. **Roster integrity:** Once financial activity is recorded, member changes must
   use a future, separately designed adjustment workflow rather than rewriting
   history.
3. **Auction launch scope:** A placeholder is not a complete auction feature. The
   feature must be implemented fully or hidden before public launch.
4. **Paid plans:** UI copy must not promise limits or benefits that the backend does
   not enforce.

## Evidence rules

- A checkbox is marked complete only when its evidence is linked in a pull request,
  test report, staging run, production runbook, or legal/design approval.
- Manual testing records the tester, environment, date, build commit, and result.
- Production credentials, invite tokens, user data, and private phone numbers must
  never be copied into this repository as evidence.

## Local/PR foundation evidence awaiting staging confirmation

- Requirements/design: `specs/launch_hardening_foundation_design.md`
- Database implementation: `supabase/migrations/0013_launch_hardening_foundation.sql`
- Invite-claim forward fix: `supabase/migrations/0014_fix_invite_claim_ambiguity.sql`
- Guarded production reconciliation: `supabase/migrations/0015_repair_draw_schedule_invariants.sql`
- Least-privilege RPC/Data API grants: `supabase/migrations/0016_harden_data_api_privileges.sql`
- RLS/index optimization: `supabase/migrations/0017_optimize_rls_plans.sql`
- Hosted audit evidence: `docs/SUPABASE_PRODUCTION_AUDIT_2026-08-04.md`
- Transactional integration test: `supabase/tests/0013_launch_hardening_foundation.test.sql`
- Production-like reconciliation fixture/tests: `supabase/tests/0015_production_reconciliation.fixture.sql`, `supabase/tests/0015_production_reconciliation.unsafe.sql`, `supabase/tests/0015_production_reconciliation.test.sql`
- Pure regression tests: `src/lib/__tests__/`
- Browser journeys: `e2e/tests/launch-journeys.spec.ts`
- Protected local orchestration: `scripts/run-e2e-local.mjs`
- Browser/CI configuration: `playwright.config.ts`, `.github/workflows/ci.yml`
- Local gates to record per release: ESLint, TypeScript, Vitest, clean local
  migration/integration run, production Next.js build, and Playwright
- 2026-08-04 local E2E evidence: 4/4 desktop/mobile standard run and 8/8
  `--repeat-each=2` run; hosted staging not yet configured
- 2026-08-04 hosted read-only evidence: production schema matches `0012`, hosted
  migration history is empty, two committee matrices are structurally valid, and
  one committee has six archived-repair-eligible scheduled draws outside its
  duration
- 2026-08-04 reconciliation evidence: production-like migration fixture, database
  lint, lifecycle SQL integration, production build, and desktop/mobile Playwright
  all pass locally; ESLint, TypeScript, and 71/71 Vitest assertions also pass
- 2026-08-05 staging decision: remain on Free; both account-wide active project
  slots are occupied, so `docs/FREE_STAGING_STRATEGY.md` defines the disposable
  local/CI gate and keeps hosted staging and Vercel Preview data QA open

These files are implementation evidence, not production approval. Gate checkboxes
remain open until their staging/production or product/legal evidence is attached
to an approved release.
