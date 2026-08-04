-- ============================================
-- CommitteeKart: Harden Data API Privileges
-- ============================================
--
-- Older hosted projects granted broad table and function privileges to Data API
-- roles by default. RLS remains the row-level boundary, while these grants add a
-- least-privilege boundary and prevent future objects from being auto-exposed.

-- Future public objects must be explicitly exposed by a reviewed migration.
-- Function EXECUTE is granted to PUBLIC by PostgreSQL's global default. A
-- schema-local revoke cannot override that global grant, so revoke it globally
-- for application objects created by the postgres migration owner.
alter default privileges for role postgres
  revoke execute on functions from public, anon, authenticated;

alter default privileges for role postgres in schema public
  revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on functions from public, anon, authenticated;

-- Rebuild current table privileges from a known baseline. This removes legacy
-- TRUNCATE, TRIGGER, REFERENCES, and MAINTAIN privileges from browser roles.
revoke all on table
  public.profiles,
  public.committees,
  public.members,
  public.contributions,
  public.draws
from anon, authenticated;

grant select, update on table public.profiles to authenticated;
grant select, insert, update, delete on table public.committees to authenticated;
grant select, insert, update, delete on table public.members to authenticated;
grant select, insert, update, delete on table public.contributions to authenticated;
grant select, insert, update, delete on table public.draws to authenticated;

-- Remove inherited legacy EXECUTE grants, then expose only the RPC surface the
-- web application uses. Trigger/helper functions remain private.
revoke all on function public.add_committee_member(uuid, text, text)
  from public, anon, authenticated;
revoke all on function public.claim_member_profile(text)
  from public, anon, authenticated;
revoke all on function public.committee_due_date(date, integer)
  from public, anon, authenticated;
revoke all on function public.create_committee_atomic(
  text, text, numeric, integer, public.draw_type, date, jsonb, integer[]
) from public, anon, authenticated;
revoke all on function public.get_committee_for_invite(uuid)
  from public, anon, authenticated;
revoke all on function public.get_committee_member_roster(uuid)
  from public, anon, authenticated;
revoke all on function public.get_committee_progress(uuid)
  from public, anon, authenticated;
revoke all on function public.get_joined_committees()
  from public, anon, authenticated;
revoke all on function public.get_member_by_invite_token(text)
  from public, anon, authenticated;
revoke all on function public.handle_new_user()
  from public, anon, authenticated;
revoke all on function public.is_committee_member(uuid)
  from public, anon, authenticated;
revoke all on function public.lock_committee_roster_on_activity()
  from public, anon, authenticated;
revoke all on function public.remove_committee_member(uuid, uuid)
  from public, anon, authenticated;

grant execute on function public.add_committee_member(uuid, text, text)
  to authenticated;
grant execute on function public.claim_member_profile(text)
  to authenticated;
grant execute on function public.create_committee_atomic(
  text, text, numeric, integer, public.draw_type, date, jsonb, integer[]
) to authenticated;
grant execute on function public.get_committee_member_roster(uuid)
  to authenticated;
grant execute on function public.get_committee_progress(uuid)
  to authenticated;
grant execute on function public.get_joined_committees()
  to authenticated;
grant execute on function public.is_committee_member(uuid)
  to authenticated;
grant execute on function public.remove_committee_member(uuid, uuid)
  to authenticated;

grant execute on function public.get_committee_for_invite(uuid)
  to anon, authenticated;
grant execute on function public.get_member_by_invite_token(text)
  to anon, authenticated;
