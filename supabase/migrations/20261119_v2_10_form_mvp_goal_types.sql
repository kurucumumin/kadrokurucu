-- KadroKurucu v2.10 upgrade
-- Adds penalty goals, own goals, MVP voting and cached MVP winner fields.
-- Form rating is calculated in Flutter from completed match history, so it does
-- not require a persisted player column.

begin;

-- ---------------------------------------------------------------------------
-- 1) EXTRA MATCH EVENT TYPES
-- ---------------------------------------------------------------------------

alter table public.match_events
  drop constraint if exists match_events_event_type_check;

alter table public.match_events
  add constraint match_events_event_type_check
  check (event_type in (
    'goal',
    'penalty_goal',
    'own_goal',
    'yellow_card',
    'red_card'
  ));

-- ---------------------------------------------------------------------------
-- 2) MVP WINNER SNAPSHOT ON MATCHES
-- ---------------------------------------------------------------------------

alter table public.matches
  add column if not exists mvp_player_id bigint null
    references public.players(id) on delete set null;

alter table public.matches
  add column if not exists mvp_player_name text null;

create index if not exists matches_mvp_player_id_idx
  on public.matches (mvp_player_id)
  where mvp_player_id is not null;

-- ---------------------------------------------------------------------------
-- 3) MVP VOTES
-- One vote per authenticated user per completed match.
-- ---------------------------------------------------------------------------

create table if not exists public.match_mvp_votes (
  match_id text not null references public.matches(id) on delete cascade,
  voter_user_id uuid not null references auth.users(id) on delete cascade,
  player_id bigint not null references public.players(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (match_id, voter_user_id)
);

create index if not exists match_mvp_votes_player_id_idx
  on public.match_mvp_votes (player_id);
create index if not exists match_mvp_votes_match_id_idx
  on public.match_mvp_votes (match_id);

alter table public.match_mvp_votes enable row level security;

revoke all on table public.match_mvp_votes from anon, authenticated;
grant select, insert, update, delete on table public.match_mvp_votes to authenticated;

-- A player may read their own vote. Organizer/Admin may inspect all votes.
drop policy if exists "mvp_votes_select_own_or_staff" on public.match_mvp_votes;
create policy "mvp_votes_select_own_or_staff"
on public.match_mvp_votes for select
to authenticated
using (
  voter_user_id = (select auth.uid())
  or public.is_kadro_staff()
);

-- Only a player who actually played in the completed match may vote, and the
-- selected MVP candidate must also have played in that match.
drop policy if exists "mvp_votes_insert_own" on public.match_mvp_votes;
create policy "mvp_votes_insert_own"
on public.match_mvp_votes for insert
to authenticated
with check (
  voter_user_id = (select auth.uid())
  and public.current_player_id() is not null
  and exists (
    select 1
    from public.matches m
    where m.id = match_id
      and m.is_completed = true
  )
  and exists (
    select 1
    from public.match_players voter_mp
    where voter_mp.match_id = match_id
      and voter_mp.player_snapshot_id = public.current_player_id()
  )
  and exists (
    select 1
    from public.match_players candidate_mp
    where candidate_mp.match_id = match_id
      and candidate_mp.player_snapshot_id = player_id
  )
);

drop policy if exists "mvp_votes_update_own" on public.match_mvp_votes;
create policy "mvp_votes_update_own"
on public.match_mvp_votes for update
to authenticated
using (voter_user_id = (select auth.uid()))
with check (
  voter_user_id = (select auth.uid())
  and public.current_player_id() is not null
  and exists (
    select 1
    from public.matches m
    where m.id = match_id
      and m.is_completed = true
  )
  and exists (
    select 1
    from public.match_players voter_mp
    where voter_mp.match_id = match_id
      and voter_mp.player_snapshot_id = public.current_player_id()
  )
  and exists (
    select 1
    from public.match_players candidate_mp
    where candidate_mp.match_id = match_id
      and candidate_mp.player_snapshot_id = player_id
  )
);

drop policy if exists "mvp_votes_delete_own" on public.match_mvp_votes;
create policy "mvp_votes_delete_own"
on public.match_mvp_votes for delete
to authenticated
using (voter_user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- 4) KEEP THE AGGREGATED MVP WINNER ON matches
-- A tie deliberately produces no single MVP until one player leads the vote.
-- ---------------------------------------------------------------------------

create or replace function public.recompute_match_mvp()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_match_id text;
  v_max_votes integer;
  v_winner_count integer;
  v_player_id bigint;
  v_player_name text;
begin
  if tg_op = 'DELETE' then
    v_match_id := old.match_id;
  else
    v_match_id := new.match_id;
  end if;

  select max(vote_count)::integer
  into v_max_votes
  from (
    select player_id, count(*)::integer as vote_count
    from public.match_mvp_votes
    where match_id = v_match_id
    group by player_id
  ) votes;

  if v_max_votes is null then
    update public.matches
    set mvp_player_id = null,
        mvp_player_name = null,
        updated_at = now()
    where id = v_match_id;
    return null;
  end if;

  select count(*)::integer
  into v_winner_count
  from (
    select player_id
    from public.match_mvp_votes
    where match_id = v_match_id
    group by player_id
    having count(*) = v_max_votes
  ) winners;

  if v_winner_count <> 1 then
    update public.matches
    set mvp_player_id = null,
        mvp_player_name = null,
        updated_at = now()
    where id = v_match_id;
    return null;
  end if;

  select votes.player_id, p.name
  into v_player_id, v_player_name
  from (
    select player_id
    from public.match_mvp_votes
    where match_id = v_match_id
    group by player_id
    having count(*) = v_max_votes
    limit 1
  ) votes
  join public.players p on p.id = votes.player_id;

  update public.matches
  set mvp_player_id = v_player_id,
      mvp_player_name = v_player_name,
      updated_at = now()
  where id = v_match_id;

  return null;
end;
$$;

revoke execute on function public.recompute_match_mvp()
  from public, anon, authenticated;

drop trigger if exists match_mvp_votes_recompute on public.match_mvp_votes;
create trigger match_mvp_votes_recompute
after insert or update of player_id or delete
on public.match_mvp_votes
for each row execute function public.recompute_match_mvp();

-- ---------------------------------------------------------------------------
-- 5) RESULT RPC: regular goal + penalty goal credit the player.
-- Own goal credits the opposite team score and does not increase player goals.
-- ---------------------------------------------------------------------------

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

    if v_type not in (
      'goal',
      'penalty_goal',
      'own_goal',
      'yellow_card',
      'red_card'
    ) then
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
    where match_id = p_match_id
      and event_type in ('goal', 'penalty_goal')
    group by player_snapshot_id
  ) counts
  where mp.match_id = p_match_id
    and mp.player_snapshot_id = counts.player_snapshot_id;

  select count(*)::integer
  into goals_a
  from public.match_events
  where match_id = p_match_id
    and (
      (event_type in ('goal', 'penalty_goal') and team = 'A')
      or (event_type = 'own_goal' and team = 'B')
    );

  select count(*)::integer
  into goals_b
  from public.match_events
  where match_id = p_match_id
    and (
      (event_type in ('goal', 'penalty_goal') and team = 'B')
      or (event_type = 'own_goal' and team = 'A')
    );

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

revoke execute on function public.update_match_result_v28(text, integer, integer, jsonb)
  from public, anon;
grant execute on function public.update_match_result_v28(text, integer, integer, jsonb)
  to authenticated;

commit;
