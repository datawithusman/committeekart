-- ============================================
-- CommitteeKart: Repair Draw Schedule Invariants
-- ============================================
--
-- Production audit evidence showed one legacy committee with scheduled draw
-- rows beyond its declared duration. This migration only removes rows that are:
--
-- 1. outside the committee's valid month range, and
-- 2. still in the scheduled state.
--
-- Every removed row is copied to a private archive first. The migration aborts
-- without changing data if any other committee, member, contribution, amount,
-- due-date, or draw invariant is inconsistent.

set local lock_timeout = '5s';
set local statement_timeout = '60s';

create schema if not exists private;

revoke all on schema private from public, anon, authenticated;

create table if not exists private.draw_schedule_repair_0015 (
  original_id uuid primary key,
  committee_id uuid not null,
  month_index integer not null,
  member_id uuid not null,
  amount numeric(12,2) not null,
  status text not null,
  created_at timestamptz not null,
  archived_at timestamptz not null default now()
);

revoke all on table private.draw_schedule_repair_0015
  from public, anon, authenticated;

do $$
begin
  if exists (
    select 1
    from public.committees c
    where c.member_count <> c.duration_months
       or (
         select count(*)
         from public.members m
         where m.committee_id = c.id
       ) <> c.member_count
  ) then
    raise exception
      'Draw repair aborted: committee member or duration counts are inconsistent.';
  end if;

  if exists (
    select 1
    from public.draws d
    inner join public.committees c on c.id = d.committee_id
    left join public.members m
      on m.id = d.member_id
     and m.committee_id = d.committee_id
    where m.id is null
       or d.amount is distinct from c.monthly_amount * c.member_count
  ) then
    raise exception
      'Draw repair aborted: a draw has an invalid member or pot amount.';
  end if;

  if exists (
    select 1
    from public.committees c
    left join public.draws d
      on d.committee_id = c.id
     and d.month_index >= 0
     and d.month_index < c.duration_months
    group by c.id, c.member_count, c.duration_months
    having count(d.id) <> c.duration_months
       or count(distinct d.member_id) <> c.member_count
       or min(d.month_index) is distinct from 0
       or max(d.month_index) is distinct from c.duration_months - 1
  ) then
    raise exception
      'Draw repair aborted: the valid draw range is incomplete or duplicated.';
  end if;

  if exists (
    select 1
    from public.draws d
    inner join public.committees c on c.id = d.committee_id
    where (d.month_index < 0 or d.month_index >= c.duration_months)
      and d.status <> 'scheduled'
  ) then
    raise exception
      'Draw repair aborted: a non-scheduled draw exists outside the valid range.';
  end if;

  if exists (
    select 1
    from public.contributions con
    inner join public.committees c on c.id = con.committee_id
    left join public.members m
      on m.id = con.member_id
     and m.committee_id = con.committee_id
    where m.id is null
       or con.month_index < 0
       or con.month_index >= c.duration_months
       or con.amount is distinct from c.monthly_amount
       or con.due_date is distinct from
         public.committee_due_date(c.start_date, con.month_index)
  ) then
    raise exception
      'Draw repair aborted: the contribution matrix contains invalid rows.';
  end if;

  if exists (
    select 1
    from public.committees c
    left join public.contributions con on con.committee_id = c.id
    group by c.id, c.member_count, c.duration_months
    having count(con.id) <> c.member_count * c.duration_months
  ) then
    raise exception
      'Draw repair aborted: the contribution matrix is incomplete.';
  end if;

  insert into private.draw_schedule_repair_0015 (
    original_id,
    committee_id,
    month_index,
    member_id,
    amount,
    status,
    created_at
  )
  select
    d.id,
    d.committee_id,
    d.month_index,
    d.member_id,
    d.amount,
    d.status,
    d.created_at
  from public.draws d
  inner join public.committees c on c.id = d.committee_id
  where d.month_index < 0 or d.month_index >= c.duration_months
  on conflict (original_id) do nothing;

  if exists (
    select 1
    from public.draws d
    inner join public.committees c on c.id = d.committee_id
    left join private.draw_schedule_repair_0015 a
      on a.original_id = d.id
    where (d.month_index < 0 or d.month_index >= c.duration_months)
      and (
        a.original_id is null
        or a.committee_id is distinct from d.committee_id
        or a.month_index is distinct from d.month_index
        or a.member_id is distinct from d.member_id
        or a.amount is distinct from d.amount
        or a.status is distinct from d.status
        or a.created_at is distinct from d.created_at
      )
  ) then
    raise exception
      'Draw repair aborted: an out-of-range draw was not archived exactly.';
  end if;

  delete from public.draws d
  using public.committees c, private.draw_schedule_repair_0015 a
  where d.committee_id = c.id
    and d.id = a.original_id
    and (d.month_index < 0 or d.month_index >= c.duration_months)
    and d.status = 'scheduled';

  if exists (
    select 1
    from public.committees c
    left join public.draws d on d.committee_id = c.id
    group by c.id, c.member_count, c.duration_months
    having count(d.id) <> c.duration_months
       or count(distinct d.member_id) <> c.member_count
       or min(d.month_index) is distinct from 0
       or max(d.month_index) is distinct from c.duration_months - 1
  ) then
    raise exception
      'Draw repair failed: the final draw schedule is inconsistent.';
  end if;

  if exists (
    select 1
    from public.members m
    left join public.draws d
      on d.committee_id = m.committee_id
     and d.member_id = m.id
    where d.id is null
       or m.draw_month_index is distinct from d.month_index
  ) then
    raise exception
      'Draw repair failed: member draw assignments are inconsistent.';
  end if;
end;
$$;
