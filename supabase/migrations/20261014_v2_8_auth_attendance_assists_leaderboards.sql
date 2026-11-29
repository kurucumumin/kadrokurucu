-- KadroKurucu v2.8 consolidated upgrade
-- Requires the v2.3 schema/migrations to have been applied first.
-- Adds: Supabase Auth binding, Player/Organizer/Admin roles, secure RLS,
-- match venue/duration/notes, attendance, assists and card events.

begin;

-- ---------------------------------------------------------------------------
-- 1) AUTH PROFILE + ROLES
-- ---------------------------------------------------------------------------

alter table public.players
  add column if not exists auth_user_id uuid null references auth.users(id) on delete set null;

create unique index if not exists players_auth_user_id_unique
  on public.players (auth_user_id)
  where auth_user_id is not null;

create table if not exists public.app_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null default '',
  role text not null default 'player' check (role in ('player', 'organizer', 'admin')),
  player_id bigint null unique references public.players(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.app_users (user_id, email, role)
  values (new.id, coalesce(new.email, ''), 'player')
  on conflict (user_id) do update
    set email = excluded.email,
        updated_at = now();
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_kadrokurucu on auth.users;
create trigger on_auth_user_created_kadrokurucu
after insert or update of email on auth.users
for each row execute function public.handle_new_auth_user();

revoke execute on function public.handle_new_auth_user() from public, anon, authenticated;

-- Backfill accounts created before this migration.
insert into public.app_users (user_id, email, role)
select id, coalesce(email, ''), 'player'
from auth.users
on conflict (user_id) do update
set email = excluded.email;

create or replace function public.current_player_id()
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select player_id
  from public.app_users
  where user_id = auth.uid()
  limit 1;
$$;

create or replace function public.is_kadro_staff()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.app_users
    where user_id = auth.uid()
      and role in ('organizer', 'admin')
  );
$$;

create or replace function public.is_kadro_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.app_users
    where user_id = auth.uid()
      and role = 'admin'
  );
$$;

create or replace function public.claim_player_profile(p_player_id bigint)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  existing_auth uuid;
  existing_player bigint;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select auth_user_id into existing_auth
  from public.players
  where id = p_player_id
  for update;

  if not found then
    raise exception 'Player not found';
  end if;

  if existing_auth is not null and existing_auth <> auth.uid() then
    raise exception 'This player profile is already linked to another account';
  end if;

  select player_id into existing_player
  from public.app_users
  where user_id = auth.uid()
  for update;

  if existing_player is not null and existing_player <> p_player_id then
    raise exception 'This account is already linked to another player';
  end if;

  update public.players
  set auth_user_id = auth.uid()
  where id = p_player_id;

  update public.app_users
  set player_id = p_player_id,
      updated_at = now()
  where user_id = auth.uid();
end;
$$;

revoke execute on function public.claim_player_profile(bigint) from public, anon;
revoke execute on function public.current_player_id() from public;
revoke execute on function public.is_kadro_staff() from public;
revoke execute on function public.is_kadro_admin() from public;
grant execute on function public.claim_player_profile(bigint) to authenticated;
grant execute on function public.current_player_id() to anon, authenticated;
grant execute on function public.is_kadro_staff() to anon, authenticated;
grant execute on function public.is_kadro_admin() to anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2) MATCH PLANNING + ATTENDANCE
-- ---------------------------------------------------------------------------

alter table public.matches add column if not exists venue text not null default '';
alter table public.matches add column if not exists notes text not null default '';
alter table public.matches add column if not exists duration_minutes integer not null default 60;

alter table public.matches drop constraint if exists matches_duration_minutes_check;
alter table public.matches add constraint matches_duration_minutes_check
  check (duration_minutes between 20 and 180);

create table if not exists public.match_attendance (
  match_id text not null references public.matches(id) on delete cascade,
  player_id bigint not null references public.players(id) on delete cascade,
  status text not null check (status in ('going', 'maybe', 'not_going')),
  responded_at timestamptz not null default now(),
  primary key (match_id, player_id)
);

create index if not exists match_attendance_player_id_idx
  on public.match_attendance (player_id);
create index if not exists match_attendance_match_id_idx
  on public.match_attendance (match_id);

-- Existing lineups are known participants, so use them to bootstrap attendance.
insert into public.match_attendance (match_id, player_id, status)
select distinct mp.match_id, p.id, 'going'
from public.match_players mp
join public.players p on p.id = mp.player_snapshot_id
on conflict (match_id, player_id) do nothing;

-- ---------------------------------------------------------------------------
-- 3) ADVANCED MATCH EVENTS
-- ---------------------------------------------------------------------------

alter table public.match_events
  add column if not exists event_type text not null default 'goal';
alter table public.match_events
  add column if not exists assist_player_snapshot_id bigint null;
alter table public.match_events
  add column if not exists assist_player_name text null;

alter table public.match_events drop constraint if exists match_events_event_type_check;
alter table public.match_events add constraint match_events_event_type_check
  check (event_type in ('goal', 'yellow_card', 'red_card'));

update public.match_events set event_type = 'goal' where event_type is null;

create index if not exists match_events_type_idx
  on public.match_events (event_type);
create index if not exists match_events_assist_player_idx
  on public.match_events (assist_player_snapshot_id)
  where assist_player_snapshot_id is not null;

-- New v2.8 RPC: generic events, assists and cards. Aggregate match_players.goals
-- remains populated for backwards compatibility and quick historical queries.
create or replace function public.update_match_result_v28(
  p_match_id text,
  p_score_a integer,
  p_score_b integer,
  p_events jsonb default '[]'::jsonb
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  item jsonb;
  v_type text;
  v_player_id bigint;
  v_player_name text;
  v_assist_id bigint;
  v_assist_name text;
  v_team text;
  v_minute integer;
  goals_a integer;
  goals_b integer;
begin
  if not public.is_kadro_staff() then
    raise exception 'Organizer or admin role required';
  end if;

  if p_score_a < 0 or p_score_b < 0 then
    raise exception 'Score cannot be negative';
  end if;

  if not exists (select 1 from public.matches where id = p_match_id) then
    raise exception 'Match not found';
  end if;

  if jsonb_typeof(coalesce(p_events, '[]'::jsonb)) <> 'array' then
    raise exception 'Events must be a JSON array';
  end if;

  update public.match_players set goals = 0 where match_id = p_match_id;
  delete from public.match_events where match_id = p_match_id;

  for item in
    select value from jsonb_array_elements(coalesce(p_events, '[]'::jsonb))
  loop
    v_type := coalesce(item->>'type', 'goal');
    v_player_id := (item->>'player_id')::bigint;
    v_team := item->>'team';
    v_minute := case
      when item ? 'minute' and nullif(item->>'minute', '') is not null
        then (item->>'minute')::integer
      else null
    end;
    v_assist_id := case
      when item ? 'assist_player_id' and nullif(item->>'assist_player_id', '') is not null
        then (item->>'assist_player_id')::bigint
      else null
    end;

    if v_type not in ('goal', 'yellow_card', 'red_card') then
      raise exception 'Invalid event type';
    end if;
    if v_team not in ('A', 'B') then
      raise exception 'Invalid event team';
    end if;
    if v_minute is not null and (v_minute < 1 or v_minute > 180) then
      raise exception 'Event minute must be between 1 and 180';
    end if;

    select mp.player_name into v_player_name
    from public.match_players mp
    where mp.match_id = p_match_id
      and mp.player_snapshot_id = v_player_id
      and mp.team = v_team
    limit 1;

    if v_player_name is null then
      raise exception 'Player % is not part of team %', v_player_id, v_team;
    end if;

    v_assist_name := null;
    if v_type = 'goal' and v_assist_id is not null then
      if v_assist_id = v_player_id then
        raise exception 'Scorer cannot assist own goal';
      end if;
      select mp.player_name into v_assist_name
      from public.match_players mp
      where mp.match_id = p_match_id
        and mp.player_snapshot_id = v_assist_id
        and mp.team = v_team
      limit 1;
      if v_assist_name is null then
        raise exception 'Assist player must be in the same team';
      end if;
    else
      v_assist_id := null;
    end if;

    insert into public.match_events (
      match_id,
      event_type,
      player_snapshot_id,
      player_name,
      assist_player_snapshot_id,
      assist_player_name,
      team,
      minute
    ) values (
      p_match_id,
      v_type,
      v_player_id,
      v_player_name,
      v_assist_id,
      v_assist_name,
      v_team,
      v_minute
    );
  end loop;

  update public.match_players mp
  set goals = counts.goal_count
  from (
    select player_snapshot_id, count(*)::integer as goal_count
    from public.match_events
    where match_id = p_match_id and event_type = 'goal'
    group by player_snapshot_id
  ) counts
  where mp.match_id = p_match_id
    and mp.player_snapshot_id = counts.player_snapshot_id;

  select count(*)::integer into goals_a
  from public.match_events
  where match_id = p_match_id and event_type = 'goal' and team = 'A';

  select count(*)::integer into goals_b
  from public.match_events
  where match_id = p_match_id and event_type = 'goal' and team = 'B';

  if goals_a > p_score_a then
    raise exception 'Team A known goals exceed match score';
  end if;
  if goals_b > p_score_b then
    raise exception 'Team B known goals exceed match score';
  end if;

  update public.matches
  set score_a = p_score_a,
      score_b = p_score_b,
      is_completed = true,
      updated_at = now()
  where id = p_match_id;
end;
$$;

revoke execute on function public.update_match_result_v28(text, integer, integer, jsonb) from public, anon;
grant execute on function public.update_match_result_v28(text, integer, integer, jsonb)
  to authenticated;

-- The legacy v2.3 result RPC remains in the database for old clients, but it
-- must no longer be callable after secure RLS is enabled.
revoke execute on function public.update_match_result(text, integer, integer, jsonb, jsonb)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4) SECURE RLS
-- Guests can read public football data. Only staff can mutate shared data.
-- Authenticated players may mutate only their own attendance row.
-- ---------------------------------------------------------------------------

alter table public.app_users enable row level security;
alter table public.match_attendance enable row level security;

revoke all on table public.app_users from anon, authenticated;
revoke all on table public.players from anon, authenticated;
revoke all on table public.matches from anon, authenticated;
revoke all on table public.match_players from anon, authenticated;
revoke all on table public.match_events from anon, authenticated;
revoke all on table public.match_attendance from anon, authenticated;

grant select on table public.players, public.matches, public.match_players, public.match_events, public.match_attendance to anon;
grant select on table public.app_users, public.players, public.matches, public.match_players, public.match_events, public.match_attendance to authenticated;
grant insert, update, delete on table public.players, public.matches, public.match_players, public.match_events to authenticated;
grant insert, update, delete on table public.match_attendance to authenticated;
grant update on table public.app_users to authenticated;
revoke all on all sequences in schema public from anon;
grant usage, select on all sequences in schema public to authenticated;

-- Remove legacy public-write policies.
drop policy if exists "KadroKurucu public players" on public.players;
drop policy if exists "KadroKurucu public matches" on public.matches;
drop policy if exists "KadroKurucu public match players" on public.match_players;
drop policy if exists "KadroKurucu public match events" on public.match_events;

-- app_users
drop policy if exists "app_users_select_own_or_admin" on public.app_users;
create policy "app_users_select_own_or_admin"
on public.app_users for select
to authenticated
using (user_id = auth.uid() or public.is_kadro_admin());

drop policy if exists "app_users_admin_update" on public.app_users;
create policy "app_users_admin_update"
on public.app_users for update
to authenticated
using (public.is_kadro_admin())
with check (public.is_kadro_admin());

-- players
drop policy if exists "players_public_select" on public.players;
create policy "players_public_select"
on public.players for select
to anon, authenticated
using (true);

drop policy if exists "players_staff_insert" on public.players;
create policy "players_staff_insert"
on public.players for insert
to authenticated
with check (public.is_kadro_staff());

drop policy if exists "players_staff_update" on public.players;
create policy "players_staff_update"
on public.players for update
to authenticated
using (public.is_kadro_staff())
with check (public.is_kadro_staff());

drop policy if exists "players_staff_delete" on public.players;
create policy "players_staff_delete"
on public.players for delete
to authenticated
using (public.is_kadro_staff());

-- matches
drop policy if exists "matches_public_select" on public.matches;
create policy "matches_public_select"
on public.matches for select
to anon, authenticated
using (true);

drop policy if exists "matches_staff_insert" on public.matches;
create policy "matches_staff_insert"
on public.matches for insert
to authenticated
with check (public.is_kadro_staff());

drop policy if exists "matches_staff_update" on public.matches;
create policy "matches_staff_update"
on public.matches for update
to authenticated
using (public.is_kadro_staff())
with check (public.is_kadro_staff());

drop policy if exists "matches_staff_delete" on public.matches;
create policy "matches_staff_delete"
on public.matches for delete
to authenticated
using (public.is_kadro_staff());

-- match_players
drop policy if exists "match_players_public_select" on public.match_players;
create policy "match_players_public_select"
on public.match_players for select
to anon, authenticated
using (true);

drop policy if exists "match_players_staff_insert" on public.match_players;
create policy "match_players_staff_insert"
on public.match_players for insert
to authenticated
with check (public.is_kadro_staff());

drop policy if exists "match_players_staff_update" on public.match_players;
create policy "match_players_staff_update"
on public.match_players for update
to authenticated
using (public.is_kadro_staff())
with check (public.is_kadro_staff());

drop policy if exists "match_players_staff_delete" on public.match_players;
create policy "match_players_staff_delete"
on public.match_players for delete
to authenticated
using (public.is_kadro_staff());

-- match_events
drop policy if exists "match_events_public_select" on public.match_events;
create policy "match_events_public_select"
on public.match_events for select
to anon, authenticated
using (true);

drop policy if exists "match_events_staff_insert" on public.match_events;
create policy "match_events_staff_insert"
on public.match_events for insert
to authenticated
with check (public.is_kadro_staff());

drop policy if exists "match_events_staff_update" on public.match_events;
create policy "match_events_staff_update"
on public.match_events for update
to authenticated
using (public.is_kadro_staff())
with check (public.is_kadro_staff());

drop policy if exists "match_events_staff_delete" on public.match_events;
create policy "match_events_staff_delete"
on public.match_events for delete
to authenticated
using (public.is_kadro_staff());

-- attendance
drop policy if exists "attendance_public_select" on public.match_attendance;
create policy "attendance_public_select"
on public.match_attendance for select
to anon, authenticated
using (true);

drop policy if exists "attendance_self_or_staff_insert" on public.match_attendance;
create policy "attendance_self_or_staff_insert"
on public.match_attendance for insert
to authenticated
with check (public.is_kadro_staff() or player_id = public.current_player_id());

drop policy if exists "attendance_self_or_staff_update" on public.match_attendance;
create policy "attendance_self_or_staff_update"
on public.match_attendance for update
to authenticated
using (public.is_kadro_staff() or player_id = public.current_player_id())
with check (public.is_kadro_staff() or player_id = public.current_player_id());

drop policy if exists "attendance_self_or_staff_delete" on public.match_attendance;
create policy "attendance_self_or_staff_delete"
on public.match_attendance for delete
to authenticated
using (public.is_kadro_staff() or player_id = public.current_player_id());

notify pgrst, 'reload schema';

commit;

-- ---------------------------------------------------------------------------
-- ONE-TIME ADMIN PROMOTION (run manually AFTER your first successful login):
--
-- update public.app_users
-- set role = 'admin'
-- where lower(email) = lower('YOUR_EMAIL_HERE');
--
-- To promote another user later:
-- update public.app_users set role = 'organizer'
-- where lower(email) = lower('ORGANIZER_EMAIL_HERE');
-- ---------------------------------------------------------------------------
