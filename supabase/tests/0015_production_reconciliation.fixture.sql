-- Production-like legacy fixture for migrations 0015-0017.
-- Apply after resetting the disposable local database through migration 0014.

insert into auth.users (id, email, raw_user_meta_data)
values (
  '55555555-5555-4555-8555-555555555555',
  'reconciliation-organizer@example.test',
  '{"full_name":"Reconciliation Organizer"}'::jsonb
);

set role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '55555555-5555-4555-8555-555555555555',
  false
);

do $$
declare
  result record;
begin
  select * into result
  from public.create_committee_atomic(
    'Production Reconciliation Fixture',
    'Disposable local migration fixture',
    10000,
    4,
    'fixed'::public.draw_type,
    '2027-01-31',
    '[
      {"name":"Fixture Member One","phone":"03000000001"},
      {"name":"Fixture Member Two","phone":"03000000002"},
      {"name":"Fixture Member Three","phone":"03000000003"}
    ]'::jsonb,
    array[0, 1, 2, 3]
  );

  if result.error_msg is not null or result.committee_id is null then
    raise exception 'Reconciliation fixture creation failed: %', result.error_msg;
  end if;
end;
$$;

do $$
declare
  committee_uuid uuid;
  member_ids uuid[];
  extra_month integer;
begin
  select c.id into committee_uuid
  from public.committees c
  where c.name = 'Production Reconciliation Fixture';

  select array_agg(m.id order by m.draw_month_index)
  into member_ids
  from public.members m
  where m.committee_id = committee_uuid;

  for extra_month in 4..9 loop
    insert into public.draws (
      committee_id,
      month_index,
      member_id,
      amount,
      status
    ) values (
      committee_uuid,
      extra_month,
      member_ids[(extra_month % 4) + 1],
      40000,
      'scheduled'
    );
  end loop;

  update public.contributions
  set status = 'paid',
      paid_at = now(),
      payment_method = 'cash'
  where id in (
    select distinct on (con.member_id) con.id
    from public.contributions con
    where con.committee_id = committee_uuid
    order by con.member_id, con.month_index
  );

  if (select count(*) from public.draws d where d.committee_id = committee_uuid) <> 10
     or (
       select count(*)
       from public.contributions con
       where con.committee_id = committee_uuid and con.status = 'paid'
     ) <> 4 then
    raise exception 'Production-like reconciliation fixture is incomplete.';
  end if;
end;
$$;

reset role;
