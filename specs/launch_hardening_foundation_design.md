# Feature: Launch Hardening Foundation

## Objective

Make the existing CommitteeKart web MVP safe to evolve toward a Pakistan-market
launch by fixing the highest-risk data integrity, authorization, and deployment
gaps before new growth features are added.

This change set is intentionally backward compatible at the database boundary.
The replacement member-management functions keep their existing signatures so
the database migration can be applied before the web deployment.

## Requirements (EARS Format)

### Committee lifecycle

- While a user is authenticated, when they create a valid committee, the system
  shall create the committee, members, draw schedule, and contribution schedule
  in one PostgreSQL transaction.
- While committee creation is running, when any database write fails, the system
  shall roll back the complete operation and shall not leave partial records.
- While a committee has no recorded financial activity, when its organizer adds
  or removes a member, the system shall keep member count, duration, draw months,
  pot amounts, and contributions consistent.
- While a committee has recorded financial activity, when its organizer attempts
  to change the roster, the system shall reject the change with an actionable
  message instead of rewriting financial history.
- While a paid contribution is corrected back to pending, the system shall retain
  a persistent roster lock because financial activity was previously recorded.
- While a committee has two members, when the organizer attempts to remove a
  member, the system shall reject the change because a committee requires at
  least two members.

### Authorization and privacy

- While a committee organizer views a committee, the system shall show management,
  invitation, payment mutation, and export controls.
- While a claimed member views a committee, the system shall show a read-only
  roster, full draw order, aggregate progress, and only that member's contribution
  details.
- While a member views a committee, the system shall not expose invite tokens,
  other members' phone numbers, payment methods, or contribution notes.
- While a non-organizer requests the organizer CSV export, the system shall return
  HTTP 403.
- While a destructive committee deletion is requested, the system shall require
  the confirmation phrase on the server in addition to checking ownership.

### Authentication and redirects

- While a user signs up or logs in from an invite link, when authentication
  succeeds, the system shall return them to that internal invite URL.
- When an authentication form supplies an absolute, protocol-relative, malformed,
  backslash, or control-character redirect, the system shall ignore it and use
  `/dashboard`.
- When a user signs up, the system shall validate name, email, and a minimum
  eight-character password on the server before calling Supabase Auth.

### Scheduling and exports

- When a contribution due date is calculated from a date near month end, the
  system shall clamp to the final valid day of the target month.
- When user-controlled text is exported to CSV, the system shall neutralize
  spreadsheet formula prefixes and shall produce a header-safe filename.
- When a Pakistan mobile number is used for WhatsApp, the system shall normalize
  common local formats to the `92...` international form.

## Architecture

### Frontend

- Keep page-level data fetching in Server Components.
- Render organizer-only components only after a secure role check from the
  committee record and authenticated user ID.
- Add a read-only contribution presentation for members.
- Preserve invite redirects through both signup and login forms.
- Display actionable RPC errors and keep mutation buttons disabled while pending.

### Backend

- Add migration `0013_launch_hardening_foundation.sql`.
- Add `create_committee_atomic(...)` as a SECURITY DEFINER function that validates
  all inputs and creates all committee records transactionally.
- Replace `add_committee_member(...)` and `remove_committee_member(...)` with
  row-locked, activity-aware, schedule-safe implementations.
- Add member-safe roster and aggregate progress RPCs that return explicit DTO
  columns only.
- Keep Supabase RLS as the primary data boundary and repeat ownership checks in
  Server Actions and Route Handlers.
- Centralize pure validation, redirect, date, phone, and CSV helpers so their
  behavior can be regression tested without a live database.

### Security checkpoint

| Category | Decision |
|---|---|
| Authentication | Every mutation resolves the Supabase user server-side; authenticated-only RPCs reject a null `auth.uid()`. |
| Authorization | Organizer ownership is checked in SQL/Server Actions; member read RPCs verify membership before returning data. |
| Input validation | Server validation covers lengths, numeric bounds, enum values, dates, redirect paths, UUIDs, and JSON schedule permutations. |
| Output minimization | Member DTOs exclude phone, invite token, payment method, and note fields. |
| Injection | Supabase parameterized calls remain in use; CSV formula cells are neutralized; React continues to encode rendered text. |
| CSRF | Next.js Server Action Origin/Host checks and SameSite cookies remain enabled. |
| Rate limiting | Supabase Auth provider protections are retained; application-level rate limiting remains a launch-readiness follow-up. |
| Logging | Database exceptions and unexpected server failures are logged without credentials, tokens, or payment notes. |

## Database invariants

After every successful committee or roster mutation:

1. `committees.member_count = committees.duration_months`.
2. The number of `members` rows equals `member_count`.
3. Draw month indexes are contiguous from `0` to `duration_months - 1`.
4. Each member appears in exactly one draw.
5. Every draw amount equals `monthly_amount * member_count`.
6. Every member has exactly one contribution for every committee month.
7. All newly generated contribution due dates are valid calendar dates.

## Deployment sequence

1. Back up the production Supabase database.
2. Apply migration `0013` to staging and run the SQL verification queries included
   in the migration notes.
3. Run organizer and member smoke tests against the staging/preview deployment.
4. Apply migration `0013` to production. It is backward compatible with the
   current add/remove member callers.
5. Deploy the web application.
6. Run post-deploy signup, create, invite, member view, payment, export, add, and
   remove smoke tests.

Do not merge the application branch into production before the migration has been
applied. If the web deployment must be rolled back, the migration can remain in
place because its existing RPC signatures are backward compatible.

## Test strategy

- Unit: redirect sanitization, auth validation, date clamping, phone normalization,
  CSV injection protection, schedule permutations.
- Static database checks: migration syntax/lint where local tooling permits.
- Integration: staging Supabase tests for atomic rollback, roster locks, and RLS.
- E2E follow-up: Playwright coverage for organizer and member critical journeys.
- Quality gates: ESLint, strict TypeScript, Vitest, production Next.js build, and
  clean git diff review.

## Implementation plan

- [x] Add failing pure-function regression tests and observe the failures.
- [x] Implement shared validation and formatting helpers.
- [x] Harden authentication, contribution mutations, deletion, and export.
- [x] Add the transactional and role-safe Supabase migration.
- [x] Switch committee creation to the atomic RPC.
- [x] Split organizer and member presentation behavior.
- [x] Update launch, database, architecture, deployment, progress, and test docs.
- [x] Run all local quality gates and document staging-only verification gaps.
- [x] Push a reviewed branch and open a draft pull request.
