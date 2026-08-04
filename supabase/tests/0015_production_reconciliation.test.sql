-- Verification for migrations 0015-0017.
-- Run after the 0015 production-like fixture and `supabase migration up`.

begin;

do $$
declare
  committee_uuid uuid;
begin
  select c.id into committee_uuid
  from public.committees c
  where c.name = 'Production Reconciliation Fixture';

  if committee_uuid is null then
    raise exception 'Reconciliation fixture committee was not found.';
  end if;

  if (select count(*) from public.members m where m.committee_id = committee_uuid) <> 4
     or (select count(*) from public.draws d where d.committee_id = committee_uuid) <> 4
     or (
       select count(*)
       from public.contributions con
       where con.committee_id = committee_uuid
     ) <> 16 then
    raise exception 'Reconciliation changed valid committee records.';
  end if;

  if exists (
    select 1
    from public.draws d
    where d.committee_id = committee_uuid
      and (d.month_index < 0 or d.month_index >= 4)
  ) then
    raise exception 'Out-of-range draw rows remain after reconciliation.';
  end if;

  if (
    select count(*)
    from private.draw_schedule_repair_0015 a
    where a.committee_id = committee_uuid
  ) <> 6 then
    raise exception 'Deleted draw rows were not fully archived.';
  end if;

  if (
    select count(*)
    from public.contributions con
    where con.committee_id = committee_uuid and con.status = 'paid'
  ) <> 4 then
    raise exception 'Financial activity was changed by draw reconciliation.';
  end if;

  if exists (
    select 1
    from public.members m
    left join public.draws d
      on d.committee_id = m.committee_id
     and d.member_id = m.id
    where m.committee_id = committee_uuid
      and (d.id is null or m.draw_month_index is distinct from d.month_index)
  ) then
    raise exception 'Member draw assignments changed during reconciliation.';
  end if;
end;
$$;

do $$
begin
  if has_table_privilege('anon', 'public.members', 'SELECT')
     or has_table_privilege('authenticated', 'public.members', 'TRUNCATE')
     or not has_table_privilege('authenticated', 'public.members', 'SELECT') then
    raise exception 'Table privileges do not match the least-privilege model.';
  end if;

  if has_function_privilege(
       'anon',
       'public.add_committee_member(uuid,text,text)',
       'EXECUTE'
     )
     or not has_function_privilege(
       'authenticated',
       'public.add_committee_member(uuid,text,text)',
       'EXECUTE'
     )
     or has_function_privilege(
       'anon',
       'public.handle_new_user()',
       'EXECUTE'
     )
     or not has_function_privilege(
       'anon',
       'public.get_member_by_invite_token(text)',
       'EXECUTE'
     ) then
    raise exception 'Function privileges do not match the reviewed RPC surface.';
  end if;

  if has_schema_privilege('anon', 'private', 'USAGE')
     or has_table_privilege(
       'anon',
       'private.draw_schedule_repair_0015',
       'SELECT'
     ) then
    raise exception 'The reconciliation archive is exposed to the Data API.';
  end if;
end;
$$;

create table public.reconciliation_privilege_probe (id integer);

create function public.reconciliation_privilege_probe()
returns integer
language sql
as $$ select 1; $$;

do $$
begin
  if has_table_privilege(
       'anon',
       'public.reconciliation_privilege_probe',
       'SELECT'
     )
     or has_table_privilege(
       'authenticated',
       'public.reconciliation_privilege_probe',
       'SELECT'
     )
     or has_function_privilege(
       'anon',
       'public.reconciliation_privilege_probe()',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'public.reconciliation_privilege_probe()',
       'EXECUTE'
     ) then
    raise exception 'Future public objects are still auto-exposed.';
  end if;

  if to_regclass('public.idx_draws_member') is null then
    raise exception 'The draws.member_id foreign-key index is missing.';
  end if;
end;
$$;

rollback;
