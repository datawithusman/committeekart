-- Integration test for migration 0013.
-- Run against a disposable local Supabase database:
-- Get-Content -Raw supabase/tests/0013_launch_hardening_foundation.test.sql |
--   docker exec -i supabase_db_committeekart psql -U postgres -d postgres -v ON_ERROR_STOP=1

begin;

insert into auth.users (id, email, raw_user_meta_data)
values
  (
    '11111111-1111-4111-8111-111111111111',
    'organizer@example.test',
    '{"full_name":"Test Organizer"}'::jsonb
  ),
  (
    '22222222-2222-4222-8222-222222222222',
    'member@example.test',
    '{"full_name":"Test Member"}'::jsonb
  ),
  (
    '33333333-3333-4333-8333-333333333333',
    'outsider@example.test',
    '{"full_name":"Test Outsider"}'::jsonb
  ),
  (
    '44444444-4444-4444-8444-444444444444',
    'second-outsider@example.test',
    '{"full_name":"Second Test Outsider"}'::jsonb
  );

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '11111111-1111-4111-8111-111111111111',
  true
);

do $$
declare
  result record;
begin
  select * into result
  from public.create_committee_atomic(
    'Launch Test Committee',
    'Disposable integration-test data',
    10000,
    3,
    'fixed'::draw_type,
    '2027-01-31',
    '[
      {"name":"Fatima Khan","phone":"03001234567"},
      {"name":"Bilal Ahmed","phone":"03111234567"}
    ]'::jsonb,
    array[1, 0, 2]
  );

  if result.error_msg is not null or result.committee_id is null then
    raise exception 'Atomic committee creation failed: %', result.error_msg;
  end if;
end;
$$;

do $$
declare
  committee_uuid uuid;
begin
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';

  if committee_uuid is null then
    raise exception 'Created committee was not found.';
  end if;

  if (select member_count from committees where id = committee_uuid) <> 3
     or (select duration_months from committees where id = committee_uuid) <> 3
     or (select count(*) from members where committee_id = committee_uuid) <> 3
     or (select count(*) from draws where committee_id = committee_uuid) <> 3
     or (select count(*) from contributions where committee_id = committee_uuid) <> 9 then
    raise exception 'Atomic creation invariants failed.';
  end if;

  if (
    select count(distinct member_id) from draws where committee_id = committee_uuid
  ) <> 3 then
    raise exception 'Each member must appear in exactly one draw.';
  end if;

  if exists (
    select 1 from draws
    where committee_id = committee_uuid and amount <> 30000
  ) then
    raise exception 'Initial draw pot amount is incorrect.';
  end if;

  if exists (
    select 1 from contributions
    where committee_id = committee_uuid
      and month_index = 1
      and due_date <> '2027-02-28'::date
  ) then
    raise exception 'Month-end due date was not clamped to February 28.';
  end if;
end;
$$;

do $$
declare
  committee_uuid uuid;
  result record;
begin
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';

  select * into result
  from public.add_committee_member(committee_uuid, 'Sara Malik', '03221234567');

  if result.error_msg is not null or result.member_id is null then
    raise exception 'Member add failed: %', result.error_msg;
  end if;

  if (select member_count from committees where id = committee_uuid) <> 4
     or (select duration_months from committees where id = committee_uuid) <> 4
     or (select count(*) from members where committee_id = committee_uuid) <> 4
     or (select count(*) from draws where committee_id = committee_uuid) <> 4
     or (select count(*) from contributions where committee_id = committee_uuid) <> 16 then
    raise exception 'Member add invariants failed.';
  end if;

  if exists (
    select 1 from draws
    where committee_id = committee_uuid and amount <> 40000
  ) then
    raise exception 'Draw amounts were not updated after member add.';
  end if;
end;
$$;

do $$
declare
  committee_uuid uuid;
  target_member_id uuid;
  result record;
begin
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';
  select id into target_member_id
  from members where committee_id = committee_uuid and name = 'Bilal Ahmed';

  select * into result
  from public.remove_committee_member(committee_uuid, target_member_id);

  if not result.success or result.error_msg is not null then
    raise exception 'Member remove failed: %', result.error_msg;
  end if;

  if (select member_count from committees where id = committee_uuid) <> 3
     or (select duration_months from committees where id = committee_uuid) <> 3
     or (select count(*) from members where committee_id = committee_uuid) <> 3
     or (select count(*) from draws where committee_id = committee_uuid) <> 3
     or (select count(*) from contributions where committee_id = committee_uuid) <> 9 then
    raise exception 'Member remove invariants failed.';
  end if;

  if (
    select array_agg(month_index order by month_index)
    from draws where committee_id = committee_uuid
  ) <> array[0, 1, 2] then
    raise exception 'Draw months were not compacted after member remove.';
  end if;

  if exists (
    select 1 from draws
    where committee_id = committee_uuid and amount <> 30000
  ) then
    raise exception 'Draw amounts were not updated after member remove.';
  end if;
end;
$$;

do $$
declare
  committee_uuid uuid;
  result record;
begin
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';

  update contributions
  set status = 'paid', paid_at = now(), payment_method = 'cash'
  where id = (
    select id from contributions
    where committee_id = committee_uuid
    order by month_index, created_at
    limit 1
  );

  -- A correction back to pending must not erase the fact that financial
  -- activity occurred or unlock a destructive roster rewrite.
  update contributions
  set status = 'pending', paid_at = null, payment_method = null
  where id = (
    select id from contributions
    where committee_id = committee_uuid
    order by month_index, created_at
    limit 1
  );

  if (select roster_locked_at from committees where id = committee_uuid) is null then
    raise exception 'Persistent roster lock was not recorded.';
  end if;

  select * into result
  from public.add_committee_member(committee_uuid, 'Blocked Member', null);

  if result.error_msg is null then
    raise exception 'Roster change was not blocked after reverted financial activity.';
  end if;

  if (select member_count from committees where id = committee_uuid) <> 3 then
    raise exception 'Blocked roster change mutated the committee.';
  end if;
end;
$$;

do $$
declare
  committee_uuid uuid;
begin
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';

  update members
  set user_id = '22222222-2222-4222-8222-222222222222'
  where committee_id = committee_uuid and name = 'Fatima Khan';
end;
$$;

reset role;
select set_config(
  'test.invite_token',
  (
    select invite_token from members
    where name = 'Fatima Khan'
      and committee_id = (
        select id from committees where name = 'Launch Test Committee'
      )
  ),
  true
);
set local role anon;
select set_config(
  'request.jwt.claim.sub',
  '33333333-3333-4333-8333-333333333333',
  true
);

do $$
declare
  invite_result record;
begin
  select * into invite_result
  from public.get_member_by_invite_token(current_setting('test.invite_token'));

  if invite_result.id is null
     or invite_result.phone is not null
     or invite_result.invite_token is not null
     or invite_result.user_id <> '00000000-0000-0000-0000-000000000000'::uuid then
    raise exception 'Public invite lookup exposed private member fields.';
  end if;
end;
$$;

reset role;
select set_config(
  'test.claim_invite_token',
  (
    select invite_token from members
    where name = 'Sara Malik'
      and committee_id = (
        select id from committees where name = 'Launch Test Committee'
      )
  ),
  true
);
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '33333333-3333-4333-8333-333333333333',
  true
);

do $$
declare
  committee_uuid uuid;
  claim_result record;
begin
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';

  select * into claim_result
  from public.claim_member_profile(current_setting('test.claim_invite_token'));

  if not claim_result.success
     or claim_result.error is not null
     or claim_result.committee_id <> committee_uuid then
    raise exception 'Invite claim failed: %', claim_result.error;
  end if;
end;
$$;

reset role;
do $$
begin
  if not exists (
    select 1 from members m
    inner join committees c on c.id = m.committee_id
    where c.name = 'Launch Test Committee'
      and m.name = 'Sara Malik'
      and m.user_id = '33333333-3333-4333-8333-333333333333'
  ) then
    raise exception 'Invite claim did not link the member account.';
  end if;
end;
$$;

set local role authenticated;

select set_config(
  'request.jwt.claim.sub',
  '22222222-2222-4222-8222-222222222222',
  true
);

do $$
declare
  committee_uuid uuid;
begin
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';

  if (
    select count(*) from public.get_committee_member_roster(committee_uuid)
  ) <> 3 then
    raise exception 'Member-safe roster did not return the full draw roster.';
  end if;

  if (
    select total_contributions
    from public.get_committee_progress(committee_uuid)
  ) <> 9 then
    raise exception 'Member aggregate progress is incorrect.';
  end if;
end;
$$;

select set_config(
  'request.jwt.claim.sub',
  '44444444-4444-4444-8444-444444444444',
  true
);

do $$
declare
  committee_uuid uuid;
begin
  reset role;
  select id into committee_uuid
  from committees where name = 'Launch Test Committee';
  set local role authenticated;

  begin
    perform * from public.get_committee_member_roster(committee_uuid);
    raise exception 'Unauthorized roster request unexpectedly succeeded.';
  exception
    when insufficient_privilege then
      null;
  end;
end;
$$;

reset role;
rollback;
