-- ============================================
-- CommitteeKart: Optimize RLS Plans
-- ============================================
--
-- Cache auth.uid() once per statement inside RLS policies and add the missing
-- foreign-key index used by member draw lookups and cascading deletes.

create index if not exists idx_draws_member on public.draws(member_id);

create or replace function public.is_committee_member(committee_uuid uuid)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1
    from public.members m
    where m.committee_id = committee_uuid
      and m.user_id = (select auth.uid())
  );
$$;

drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
on public.profiles for select
to authenticated
using ((select auth.uid()) = id);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
on public.profiles for update
to authenticated
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id);

drop policy if exists "Organizers manage their committees" on public.committees;
create policy "Organizers manage their committees"
on public.committees
to authenticated
using ((select auth.uid()) = organizer_id)
with check ((select auth.uid()) = organizer_id);

drop policy if exists "Members can view committees they joined" on public.committees;
create policy "Members can view committees they joined"
on public.committees for select
to authenticated
using (public.is_committee_member(id));

drop policy if exists "Members view their own row" on public.members;
create policy "Members view their own row"
on public.members for select
to authenticated
using (
  user_id = (select auth.uid())
  or exists (
    select 1
    from public.committees c
    where c.id = members.committee_id
      and c.organizer_id = (select auth.uid())
  )
);

drop policy if exists "Organizers manage members" on public.members;
create policy "Organizers manage members"
on public.members
to authenticated
using (
  exists (
    select 1
    from public.committees c
    where c.id = members.committee_id
      and c.organizer_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.committees c
    where c.id = members.committee_id
      and c.organizer_id = (select auth.uid())
  )
);

drop policy if exists "Members view their contributions" on public.contributions;
create policy "Members view their contributions"
on public.contributions for select
to authenticated
using (
  exists (
    select 1
    from public.members m
    where m.id = contributions.member_id
      and m.user_id = (select auth.uid())
  )
);

drop policy if exists "Organizers manage contributions" on public.contributions;
create policy "Organizers manage contributions"
on public.contributions
to authenticated
using (
  exists (
    select 1
    from public.committees c
    where c.id = contributions.committee_id
      and c.organizer_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.committees c
    where c.id = contributions.committee_id
      and c.organizer_id = (select auth.uid())
  )
);

drop policy if exists "Members view draws" on public.draws;
create policy "Members view draws"
on public.draws for select
to authenticated
using (
  exists (
    select 1
    from public.committees c
    where c.id = draws.committee_id
      and c.organizer_id = (select auth.uid())
  )
  or exists (
    select 1
    from public.members m
    where m.committee_id = draws.committee_id
      and m.user_id = (select auth.uid())
  )
);

drop policy if exists "Organizers manage draws" on public.draws;
create policy "Organizers manage draws"
on public.draws
to authenticated
using (
  exists (
    select 1
    from public.committees c
    where c.id = draws.committee_id
      and c.organizer_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.committees c
    where c.id = draws.committee_id
      and c.organizer_id = (select auth.uid())
  )
);

-- CREATE INDEX CONCURRENTLY cannot run inside the CLI migration transaction.
-- The production audit found only 14 draw rows, so this transactional index build
-- has a bounded lock window and keeps fresh/staging schemas reproducible.
