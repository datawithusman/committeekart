-- Convert one out-of-range fixture draw into a non-repairable state.
-- Migration 0015 must abort without archiving or deleting any draw rows.

update public.draws d
set status = 'completed'
from public.committees c
where c.id = d.committee_id
  and c.name = 'Production Reconciliation Fixture'
  and d.month_index = 9;

do $$
declare
  committee_uuid uuid;
begin
  select c.id into committee_uuid
  from public.committees c
  where c.name = 'Production Reconciliation Fixture';

  if (
    select count(*)
    from public.draws d
    where d.committee_id = committee_uuid and d.status = 'completed'
  ) <> 1 then
    raise exception 'Unsafe reconciliation fixture was not created.';
  end if;
end;
$$;
