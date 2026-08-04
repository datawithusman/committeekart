-- ============================================
-- CommitteeKart: Launch Hardening Foundation
-- ============================================
--
-- Goals:
-- 1. Create a committee and all child records in one transaction.
-- 2. Keep roster, duration, draws, pot amounts, and contributions consistent.
-- 3. Prevent roster changes after financial activity has been recorded.
-- 4. Provide member-safe DTO functions without exposing phone numbers or tokens.
-- 5. Restrict SECURITY DEFINER function execution to the intended roles.
--
-- Deployment order:
-- - Apply this migration before deploying the matching application code.
-- - Existing add/remove RPC signatures remain backward compatible.
-- ============================================


-- ============================================
-- 1. EXPLICIT DATA API PRIVILEGES
-- ============================================
-- New Supabase projects no longer auto-expose newly created public tables.
-- Explicit grants make fresh environments reproducible; RLS still filters rows.

revoke all on table profiles, committees, members, contributions, draws from anon;

grant select, update on table profiles to authenticated;
grant select, insert, update, delete on table committees to authenticated;
grant select, insert, update, delete on table members to authenticated;
grant select, insert, update, delete on table contributions to authenticated;
grant select, insert, update, delete on table draws to authenticated;


-- ============================================
-- 2. PERSISTENT ROSTER LOCK
-- ============================================
-- Once money/draw activity has ever been recorded, reverting the visible status
-- must not make destructive roster rewrites possible again.

alter table committees
  add column if not exists roster_locked_at timestamptz;

create or replace function public.lock_committee_roster_on_activity()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update committees
  set roster_locked_at = coalesce(roster_locked_at, now())
  where id = new.committee_id;

  return new;
end;
$$;

revoke all on function public.lock_committee_roster_on_activity() from public;

drop trigger if exists lock_roster_on_contribution_activity on contributions;
create trigger lock_roster_on_contribution_activity
after insert or update on contributions
for each row
when (
  new.status <> 'pending'
  or new.paid_at is not null
  or new.payment_method is not null
  or new.note is not null
)
execute function public.lock_committee_roster_on_activity();

drop trigger if exists lock_roster_on_completed_draw on draws;
create trigger lock_roster_on_completed_draw
after insert or update on draws
for each row
when (new.status = 'completed')
execute function public.lock_committee_roster_on_activity();

-- Preserve activity history for committees that existed before this migration.
update committees c
set roster_locked_at = coalesce(c.roster_locked_at, now())
where exists (
  select 1 from contributions con
  where con.committee_id = c.id
    and (
      con.status <> 'pending'
      or con.paid_at is not null
      or con.payment_method is not null
      or con.note is not null
    )
)
or exists (
  select 1 from draws d
  where d.committee_id = c.id and d.status = 'completed'
);


-- ============================================
-- 3. CALENDAR-SAFE DUE DATE HELPER
-- ============================================

create or replace function public.committee_due_date(
  p_start_date date,
  p_month_offset integer
)
returns date
language sql
immutable
set search_path = public
as $$
  with target_month as (
    select (
      date_trunc('month', p_start_date)::date
      + make_interval(months => p_month_offset)
    )::date as month_start
  )
  select month_start + least(
    extract(day from p_start_date)::integer - 1,
    extract(
      day from (month_start + interval '1 month' - interval '1 day')
    )::integer - 1
  )
  from target_month;
$$;

revoke all on function public.committee_due_date(date, integer) from public;


-- ============================================
-- 4. ATOMIC COMMITTEE CREATION
-- ============================================

create or replace function public.create_committee_atomic(
  p_name text,
  p_description text,
  p_monthly_amount numeric,
  p_duration_months integer,
  p_draw_type draw_type,
  p_start_date date,
  p_external_members jsonb,
  p_draw_order integer[]
)
returns table(committee_id uuid, error_msg text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_committee_id uuid := gen_random_uuid();
  v_profile_name text;
  v_profile_phone text;
  v_external_member jsonb;
  v_member_name text;
  v_member_phone text;
  v_member_id uuid;
  v_member_ids uuid[] := array[]::uuid[];
  v_total_members integer;
  v_draw_value_count integer;
  v_draw_distinct_count integer;
  v_draw_min integer;
  v_draw_max integer;
  v_month integer;
  v_draw_member_id uuid;
begin
  if v_user_id is null then
    return query select null::uuid, 'Login required.'::text;
    return;
  end if;

  p_name := btrim(coalesce(p_name, ''));
  p_description := nullif(btrim(coalesce(p_description, '')), '');

  if char_length(p_name) < 1 or char_length(p_name) > 100
     or p_name ~ '[[:cntrl:]]' then
    return query select null::uuid,
      'Committee ka naam 1 se 100 characters ke beech hona chahiye.'::text;
    return;
  end if;

  if p_description is not null and (
    char_length(p_description) > 1000 or p_description ~ '[[:cntrl:]]'
  ) then
    return query select null::uuid,
      'Description 1000 characters se lambi nahi ho sakti.'::text;
    return;
  end if;

  if p_monthly_amount is null or p_monthly_amount < 100
     or p_monthly_amount > 9999999999.99 then
    return query select null::uuid,
      'Monthly amount kam az kam Rs. 100 hona chahiye.'::text;
    return;
  end if;

  if p_start_date is null then
    return query select null::uuid, 'Start date sahi nahi hai.'::text;
    return;
  end if;

  if p_start_date < (now() at time zone 'Asia/Karachi')::date then
    return query select null::uuid,
      'Start date aaj ya future ki honi chahiye.'::text;
    return;
  end if;

  if p_external_members is null
     or jsonb_typeof(p_external_members) <> 'array' then
    return query select null::uuid, 'Members ka data sahi nahi hai.'::text;
    return;
  end if;

  v_total_members := jsonb_array_length(p_external_members) + 1;

  if v_total_members < 2 or v_total_members > 50 then
    return query select null::uuid,
      'Committee mein 2 se 50 members hone chahiye.'::text;
    return;
  end if;

  if p_duration_months is distinct from v_total_members then
    return query select null::uuid,
      format(
        'Duration (%s months) aur members (%s) barabar hone chahiye.',
        p_duration_months,
        v_total_members
      )::text;
    return;
  end if;

  if array_length(p_draw_order, 1) is distinct from v_total_members then
    return query select null::uuid, 'Draw order complete nahi hai.'::text;
    return;
  end if;

  select count(*), count(distinct draw_index), min(draw_index), max(draw_index)
  into v_draw_value_count, v_draw_distinct_count, v_draw_min, v_draw_max
  from unnest(p_draw_order) as draw_index;

  if v_draw_value_count <> v_total_members
     or v_draw_distinct_count <> v_total_members
     or v_draw_min <> 0
     or v_draw_max <> v_total_members - 1 then
    return query select null::uuid,
      'Draw order har member ko exactly ek dafa include kare.'::text;
    return;
  end if;

  select
    coalesce(nullif(btrim(full_name), ''), email, 'Organizer'),
    phone
  into v_profile_name, v_profile_phone
  from profiles
  where id = v_user_id;

  if not found then
    return query select null::uuid, 'User profile nahi mili.'::text;
    return;
  end if;

  insert into committees (
    id,
    organizer_id,
    name,
    description,
    monthly_amount,
    member_count,
    duration_months,
    draw_type,
    start_date,
    status
  ) values (
    v_committee_id,
    v_user_id,
    p_name,
    p_description,
    p_monthly_amount,
    v_total_members,
    v_total_members,
    p_draw_type,
    p_start_date,
    'active'
  );

  insert into members (
    committee_id,
    user_id,
    name,
    phone,
    invite_token
  ) values (
    v_committee_id,
    v_user_id,
    v_profile_name,
    v_profile_phone,
    null
  ) returning id into v_member_id;

  v_member_ids := array_append(v_member_ids, v_member_id);

  for v_external_member in
    select value from jsonb_array_elements(p_external_members)
  loop
    if jsonb_typeof(v_external_member) <> 'object' then
      raise exception using
        errcode = '22023',
        message = 'Member data must be a JSON object.';
    end if;

    v_member_name := btrim(coalesce(v_external_member ->> 'name', ''));
    v_member_phone := nullif(btrim(coalesce(v_external_member ->> 'phone', '')), '');

    if char_length(v_member_name) < 1 or char_length(v_member_name) > 100
       or v_member_name ~ '[[:cntrl:]]' then
      raise exception using
        errcode = '22023',
        message = 'Member name must be between 1 and 100 characters.';
    end if;

    if v_member_phone is not null and (
      char_length(v_member_phone) > 20 or v_member_phone ~ '[[:cntrl:]]'
    ) then
      raise exception using
        errcode = '22023',
        message = 'Member phone must be 20 characters or fewer.';
    end if;

    insert into members (
      committee_id,
      user_id,
      name,
      phone,
      invite_token
    ) values (
      v_committee_id,
      null,
      v_member_name,
      v_member_phone,
      gen_random_uuid()::text
    ) returning id into v_member_id;

    v_member_ids := array_append(v_member_ids, v_member_id);
  end loop;

  for v_month in 0..(v_total_members - 1) loop
    v_draw_member_id := v_member_ids[p_draw_order[v_month + 1] + 1];

    insert into draws (
      committee_id,
      month_index,
      member_id,
      amount,
      status
    ) values (
      v_committee_id,
      v_month,
      v_draw_member_id,
      p_monthly_amount * v_total_members,
      'scheduled'
    );

    update members
    set draw_month_index = v_month
    where id = v_draw_member_id;
  end loop;

  foreach v_member_id in array v_member_ids loop
    for v_month in 0..(v_total_members - 1) loop
      insert into contributions (
        committee_id,
        member_id,
        month_index,
        due_date,
        amount,
        status
      ) values (
        v_committee_id,
        v_member_id,
        v_month,
        public.committee_due_date(p_start_date, v_month),
        p_monthly_amount,
        'pending'
      );
    end loop;
  end loop;

  return query select v_committee_id, null::text;
end;
$$;

revoke all on function public.create_committee_atomic(
  text, text, numeric, integer, draw_type, date, jsonb, integer[]
) from public;
grant execute on function public.create_committee_atomic(
  text, text, numeric, integer, draw_type, date, jsonb, integer[]
) to authenticated;


-- ============================================
-- 5. SAFE MEMBER ADD
-- ============================================

drop function if exists public.add_committee_member(uuid, text, text);

create or replace function public.add_committee_member(
  p_committee_id uuid,
  p_name text,
  p_phone text default null
)
returns table(member_id uuid, invite_token text, error_msg text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_committee committees%rowtype;
  v_actual_member_count integer;
  v_actual_draw_count integer;
  v_actual_draw_member_count integer;
  v_draw_min_index integer;
  v_draw_max_index integer;
  v_new_member_id uuid := gen_random_uuid();
  v_new_token text := gen_random_uuid()::text;
  v_new_month_index integer;
  v_new_member_count integer;
  v_member_id uuid;
  v_month integer;
begin
  if auth.uid() is null then
    return query select null::uuid, null::text, 'Login required.'::text;
    return;
  end if;

  select * into v_committee
  from committees
  where id = p_committee_id
  for update;

  if not found then
    return query select null::uuid, null::text, 'Committee nahi mili.'::text;
    return;
  end if;

  if v_committee.organizer_id <> auth.uid() then
    return query select null::uuid, null::text,
      'Sirf organizer member add kar sakta hai.'::text;
    return;
  end if;

  if v_committee.status not in ('draft', 'active') then
    return query select null::uuid, null::text,
      'Completed ya cancelled committee ka roster change nahi ho sakta.'::text;
    return;
  end if;

  if v_committee.roster_locked_at is not null or exists (
    select 1 from contributions
    where committee_id = p_committee_id
      and (
        status <> 'pending'
        or paid_at is not null
        or payment_method is not null
        or note is not null
      )
  ) or exists (
    select 1 from draws
    where committee_id = p_committee_id and status = 'completed'
  ) then
    return query select null::uuid, null::text,
      'Payments ya draws record hone ke baad members change nahi kiye ja sakte.'::text;
    return;
  end if;

  select count(*) into v_actual_member_count
  from members where committee_id = p_committee_id;

  if v_actual_member_count <> v_committee.member_count
     or v_committee.member_count <> v_committee.duration_months then
    return query select null::uuid, null::text,
      'Committee data inconsistent hai. Member add karne se pehle repair required hai.'::text;
    return;
  end if;

  select count(*), count(distinct d.member_id), min(d.month_index), max(d.month_index)
  into v_actual_draw_count, v_actual_draw_member_count,
       v_draw_min_index, v_draw_max_index
  from draws d
  where d.committee_id = p_committee_id;

  if v_actual_draw_count <> v_actual_member_count
     or v_actual_draw_member_count <> v_actual_member_count
     or v_draw_min_index <> 0
     or v_draw_max_index <> v_actual_member_count - 1 then
    return query select null::uuid, null::text,
      'Draw schedule inconsistent hai. Member add karne se pehle repair required hai.'::text;
    return;
  end if;

  if v_actual_member_count >= 50 then
    return query select null::uuid, null::text,
      'Ek committee mein maximum 50 members ho sakte hain.'::text;
    return;
  end if;

  p_name := btrim(coalesce(p_name, ''));
  p_phone := nullif(btrim(coalesce(p_phone, '')), '');

  if char_length(p_name) < 1 or char_length(p_name) > 100
     or p_name ~ '[[:cntrl:]]' then
    return query select null::uuid, null::text,
      'Naam 1 se 100 characters ke beech hona chahiye.'::text;
    return;
  end if;

  if p_phone is not null and (
    char_length(p_phone) > 20 or p_phone ~ '[[:cntrl:]]'
  ) then
    return query select null::uuid, null::text,
      'Phone number 20 characters se lamba nahi ho sakta.'::text;
    return;
  end if;

  v_new_month_index := v_actual_member_count;
  v_new_member_count := v_actual_member_count + 1;

  insert into members (
    id,
    committee_id,
    name,
    phone,
    invite_token,
    draw_month_index
  ) values (
    v_new_member_id,
    p_committee_id,
    p_name,
    p_phone,
    v_new_token,
    v_new_month_index
  );

  update draws
  set amount = v_committee.monthly_amount * v_new_member_count
  where committee_id = p_committee_id;

  insert into draws (
    committee_id,
    month_index,
    member_id,
    amount,
    status
  ) values (
    p_committee_id,
    v_new_month_index,
    v_new_member_id,
    v_committee.monthly_amount * v_new_member_count,
    'scheduled'
  );

  for v_member_id in
    select id from members where committee_id = p_committee_id
  loop
    for v_month in 0..(v_new_member_count - 1) loop
      insert into contributions (
        committee_id,
        member_id,
        month_index,
        due_date,
        amount,
        status
      ) values (
        p_committee_id,
        v_member_id,
        v_month,
        public.committee_due_date(v_committee.start_date, v_month),
        v_committee.monthly_amount,
        'pending'
      )
      on conflict on constraint contributions_committee_id_member_id_month_index_key
      do update set
        due_date = excluded.due_date,
        amount = excluded.amount;
    end loop;
  end loop;

  update committees
  set member_count = v_new_member_count,
      duration_months = v_new_member_count
  where id = p_committee_id;

  return query select v_new_member_id, v_new_token, null::text;
end;
$$;

revoke all on function public.add_committee_member(uuid, text, text) from public;
grant execute on function public.add_committee_member(uuid, text, text)
  to authenticated;


-- ============================================
-- 6. SAFE MEMBER REMOVE AND SCHEDULE COMPACTION
-- ============================================

drop function if exists public.remove_committee_member(uuid, uuid);

create or replace function public.remove_committee_member(
  p_committee_id uuid,
  p_member_id uuid
)
returns table(success boolean, error_msg text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_committee committees%rowtype;
  v_target_member members%rowtype;
  v_actual_member_count integer;
  v_new_member_count integer;
  v_remaining_order uuid[];
  v_member_id uuid;
  v_month integer;
begin
  if auth.uid() is null then
    return query select false, 'Login required.'::text;
    return;
  end if;

  select * into v_committee
  from committees
  where id = p_committee_id
  for update;

  if not found then
    return query select false, 'Committee nahi mili.'::text;
    return;
  end if;

  if v_committee.organizer_id <> auth.uid() then
    return query select false,
      'Sirf organizer member remove kar sakta hai.'::text;
    return;
  end if;

  if v_committee.status not in ('draft', 'active') then
    return query select false,
      'Completed ya cancelled committee ka roster change nahi ho sakta.'::text;
    return;
  end if;

  if v_committee.roster_locked_at is not null or exists (
    select 1 from contributions
    where committee_id = p_committee_id
      and (
        status <> 'pending'
        or paid_at is not null
        or payment_method is not null
        or note is not null
      )
  ) or exists (
    select 1 from draws
    where committee_id = p_committee_id and status = 'completed'
  ) then
    return query select false,
      'Payments ya draws record hone ke baad members change nahi kiye ja sakte.'::text;
    return;
  end if;

  select count(*) into v_actual_member_count
  from members where committee_id = p_committee_id;

  if v_actual_member_count <> v_committee.member_count
     or v_committee.member_count <> v_committee.duration_months then
    return query select false,
      'Committee data inconsistent hai. Member remove karne se pehle repair required hai.'::text;
    return;
  end if;

  if v_actual_member_count <= 2 then
    return query select false,
      'Committee mein kam az kam 2 members rehne chahiye.'::text;
    return;
  end if;

  select * into v_target_member
  from members
  where id = p_member_id and committee_id = p_committee_id;

  if not found then
    return query select false, 'Member nahi mila.'::text;
    return;
  end if;

  if v_target_member.user_id = v_committee.organizer_id then
    return query select false, 'Organizer ko remove nahi kiya ja sakta.'::text;
    return;
  end if;

  select array_agg(d.member_id order by d.month_index)
  into v_remaining_order
  from draws d
  where d.committee_id = p_committee_id
    and d.member_id <> p_member_id;

  v_new_member_count := v_actual_member_count - 1;

  if coalesce(array_length(v_remaining_order, 1), 0) <> v_new_member_count
     or (
       select count(distinct member_id)
       from unnest(v_remaining_order) as member_id
     ) <> v_new_member_count then
    return query select false,
      'Draw schedule inconsistent hai. Member remove karne se pehle repair required hai.'::text;
    return;
  end if;

  delete from contributions where committee_id = p_committee_id;
  delete from draws where committee_id = p_committee_id;
  delete from members where id = p_member_id and committee_id = p_committee_id;

  for v_month in 0..(v_new_member_count - 1) loop
    v_member_id := v_remaining_order[v_month + 1];

    insert into draws (
      committee_id,
      month_index,
      member_id,
      amount,
      status
    ) values (
      p_committee_id,
      v_month,
      v_member_id,
      v_committee.monthly_amount * v_new_member_count,
      'scheduled'
    );

    update members
    set draw_month_index = v_month
    where id = v_member_id;
  end loop;

  for v_member_id in
    select id from members where committee_id = p_committee_id
  loop
    for v_month in 0..(v_new_member_count - 1) loop
      insert into contributions (
        committee_id,
        member_id,
        month_index,
        due_date,
        amount,
        status
      ) values (
        p_committee_id,
        v_member_id,
        v_month,
        public.committee_due_date(v_committee.start_date, v_month),
        v_committee.monthly_amount,
        'pending'
      );
    end loop;
  end loop;

  update committees
  set member_count = v_new_member_count,
      duration_months = v_new_member_count
  where id = p_committee_id;

  return query select true, null::text;
end;
$$;

revoke all on function public.remove_committee_member(uuid, uuid) from public;
grant execute on function public.remove_committee_member(uuid, uuid)
  to authenticated;


-- ============================================
-- 7. MEMBER-SAFE READ MODELS
-- ============================================

create or replace function public.get_committee_member_roster(
  p_committee_id uuid
)
returns table(
  id uuid,
  name text,
  draw_month_index integer,
  is_organizer boolean
)
language plpgsql
security definer
set search_path = public
stable
as $$
begin
  if auth.uid() is null or not (
    exists (
      select 1 from committees c
      where c.id = p_committee_id and c.organizer_id = auth.uid()
    )
    or public.is_committee_member(p_committee_id)
  ) then
    raise exception using errcode = '42501', message = 'Not authorized.';
  end if;

  return query
  select
    m.id,
    m.name,
    m.draw_month_index,
    (m.user_id = c.organizer_id) as is_organizer
  from members m
  inner join committees c on c.id = m.committee_id
  where m.committee_id = p_committee_id
  order by m.draw_month_index nulls last, m.created_at;
end;
$$;

revoke all on function public.get_committee_member_roster(uuid) from public;
grant execute on function public.get_committee_member_roster(uuid)
  to authenticated;


create or replace function public.get_committee_progress(
  p_committee_id uuid
)
returns table(
  total_contributions bigint,
  paid_contributions bigint,
  total_collected numeric,
  completed_draws bigint
)
language plpgsql
security definer
set search_path = public
stable
as $$
begin
  if auth.uid() is null or not (
    exists (
      select 1 from committees c
      where c.id = p_committee_id and c.organizer_id = auth.uid()
    )
    or public.is_committee_member(p_committee_id)
  ) then
    raise exception using errcode = '42501', message = 'Not authorized.';
  end if;

  return query
  select
    count(con.id),
    count(con.id) filter (where con.status = 'paid'),
    coalesce(sum(con.amount) filter (where con.status = 'paid'), 0),
    (
      select count(*) from draws d
      where d.committee_id = p_committee_id and d.status = 'completed'
    )
  from contributions con
  where con.committee_id = p_committee_id;
end;
$$;

revoke all on function public.get_committee_progress(uuid) from public;
grant execute on function public.get_committee_progress(uuid)
  to authenticated;


-- ============================================
-- 8. CLAIM HARDENING AND EXECUTE PERMISSIONS
-- ============================================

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

  select * into target_member
  from members
  where invite_token = token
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
    select 1 from members
    where committee_id = target_member.committee_id
      and user_id = auth.uid()
  ) then
    return query select false, null::uuid,
      'Aap pehle se is committee mein linked hain.'::text;
    return;
  end if;

  update members
  set user_id = auth.uid()
  where id = target_member.id and user_id is null;

  return query select true, target_member.committee_id, null::text;
end;
$$;

revoke all on function public.claim_member_profile(text) from public;
grant execute on function public.claim_member_profile(text) to authenticated;

revoke all on function public.get_joined_committees() from public;
grant execute on function public.get_joined_committees() to authenticated;

revoke all on function public.is_committee_member(uuid) from public;
grant execute on function public.is_committee_member(uuid) to authenticated;

-- Invite lookup functions are intentionally available to anon because the invite
-- landing page is public. They return only the fields required by that flow.
-- Preserve the original return signature for a backwards-compatible rollout, but
-- never return the stored phone/token or another claimant's real user UUID.
create or replace function public.get_member_by_invite_token(token text)
returns table(
  id uuid,
  committee_id uuid,
  user_id uuid,
  name text,
  phone text,
  draw_month_index integer,
  invite_token text
)
language sql
security definer
set search_path = public
stable
as $$
  select
    m.id,
    m.committee_id,
    case
      when m.user_id is null then null::uuid
      when m.user_id = auth.uid() then m.user_id
      else '00000000-0000-0000-0000-000000000000'::uuid
    end,
    m.name,
    null::text,
    m.draw_month_index,
    null::text
  from members m
  where m.invite_token = token
  limit 1;
$$;

revoke all on function public.get_member_by_invite_token(text) from public;
grant execute on function public.get_member_by_invite_token(text)
  to anon, authenticated;

revoke all on function public.get_committee_for_invite(uuid) from public;
grant execute on function public.get_committee_for_invite(uuid)
  to anon, authenticated;


-- ============================================
-- 9. POST-MIGRATION VERIFICATION (RUN MANUALLY)
-- ============================================
--
-- The following query must return zero rows:
--
-- select c.id, c.member_count, c.duration_months,
--        count(distinct m.id) as actual_members,
--        count(distinct d.id) as actual_draws
-- from committees c
-- left join members m on m.committee_id = c.id
-- left join draws d on d.committee_id = c.id
-- group by c.id
-- having c.member_count <> c.duration_months
--     or count(distinct m.id) <> c.member_count
--     or count(distinct d.id) <> c.duration_months;
--
-- The following query must also return zero rows:
--
-- select c.id
-- from committees c
-- left join contributions con on con.committee_id = c.id
-- group by c.id
-- having count(con.id) <> c.member_count * c.duration_months;
