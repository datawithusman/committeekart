-- ============================================
-- CommitteeKart: Fix Invite Claim Ambiguity
-- ============================================
--
-- PostgreSQL output-column variables in a RETURNS TABLE function share the
-- PL/pgSQL namespace with unqualified table columns. Qualify every members
-- reference so committee_id cannot resolve ambiguously during an invite claim.

create or replace function public.claim_member_profile(token text)
returns table(success boolean, committee_id uuid, error text)
language plpgsql
security definer
set search_path = public
as $$
declare
  target_member members%rowtype;
begin
  if auth.uid() is null then
    return query select false, null::uuid, 'Login required.'::text;
    return;
  end if;

  select m.* into target_member
  from members m
  where m.invite_token = token
  limit 1
  for update;

  if not found then
    return query select false, null::uuid, 'Invalid invite token.'::text;
    return;
  end if;

  if target_member.user_id = auth.uid() then
    return query select true, target_member.committee_id, null::text;
    return;
  end if;

  if target_member.user_id is not null then
    return query select false, null::uuid,
      'Yeh invite pehle se use ho chuka hai.'::text;
    return;
  end if;

  if exists (
    select 1 from members m
    where m.committee_id = target_member.committee_id
      and m.user_id = auth.uid()
  ) then
    return query select false, null::uuid,
      'Aap pehle se is committee mein linked hain.'::text;
    return;
  end if;

  update members m
  set user_id = auth.uid()
  where m.id = target_member.id and m.user_id is null;

  return query select true, target_member.committee_id, null::text;
end;
$$;

revoke all on function public.claim_member_profile(text) from public;
grant execute on function public.claim_member_profile(text) to authenticated;
