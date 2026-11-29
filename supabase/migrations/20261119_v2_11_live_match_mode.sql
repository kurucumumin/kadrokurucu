-- KadroKurucu v2.11 - Live Match Mode
-- Adds persistent match clock state and transactional live progress saving.

begin;

alter table public.matches
  add column if not exists live_status text not null default 'not_started',
  add column if not exists live_started_at timestamptz null,
  add column if not exists live_elapsed_seconds integer not null default 0;

alter table public.matches
  drop constraint if exists matches_live_status_check;
alter table public.matches
  add constraint matches_live_status_check
  check (live_status in ('not_started', 'live', 'paused', 'completed'));

alter table public.matches
  drop constraint if exists matches_live_elapsed_seconds_check;
alter table public.matches
  add constraint matches_live_elapsed_seconds_check
  check (live_elapsed_seconds >= 0);

update public.matches
set live_status = 'completed',
    live_started_at = null
where is_completed = true
  and live_status <> 'completed';

create index if not exists matches_live_status_idx
  on public.matches (live_status)
  where live_status in ('live', 'paused');

-- Keep legacy/manual result updates consistent with live mode state.
create or replace function public.normalize_match_live_status_v211()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.is_completed = true then
    if tg_op = 'UPDATE'
       and old.live_status = 'live'
       and old.live_started_at is not null then
      new.live_elapsed_seconds := old.live_elapsed_seconds + greatest(
        0,
        floor(extract(epoch from (now() - old.live_started_at)))::integer
      );
    end if;
    new.live_status := 'completed';
    new.live_started_at := null;
  end if;
  return new;
end;
$$;

revoke execute on function public.normalize_match_live_status_v211()
  from public, anon, authenticated;

drop trigger if exists matches_normalize_live_status_v211 on public.matches;
create trigger matches_normalize_live_status_v211
before insert or update of is_completed
on public.matches
for each row execute function public.normalize_match_live_status_v211();

-- Start / pause / resume / finish the persistent match clock.
create or replace function public.set_match_live_state_v211(
  p_match_id text,
  p_action text
)
returns table (
  live_status text,
  live_started_at timestamptz,
  live_elapsed_seconds integer,
  is_completed boolean
)
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_match public.matches%rowtype;
  v_elapsed integer;
begin
  if not public.is_kadro_staff() then
    raise exception 'Organizer or admin role required';
  end if;

  select * into v_match
  from public.matches
  where id = p_match_id
  for update;

  if not found then
    raise exception 'Match not found';
  end if;

  if not exists (
    select 1 from public.match_players mp where mp.match_id = p_match_id
  ) then
    raise exception 'Lineup required before live match can start';
  end if;

  if p_action in ('start', 'resume') then
    if v_match.is_completed then
      raise exception 'Completed match cannot be started';
    end if;
    if v_match.live_status = 'live' then
      -- Idempotent start/resume.
      null;
    else
      update public.matches
      set live_status = 'live',
          live_started_at = now(),
          updated_at = now()
      where id = p_match_id;
    end if;

  elsif p_action = 'pause' then
    if v_match.live_status <> 'live' then
      raise exception 'Only a live match can be paused';
    end if;
    v_elapsed := v_match.live_elapsed_seconds + greatest(
      0,
      floor(extract(epoch from (now() - v_match.live_started_at)))::integer
    );
    update public.matches
    set live_status = 'paused',
        live_started_at = null,
        live_elapsed_seconds = v_elapsed,
        updated_at = now()
    where id = p_match_id;

  elsif p_action = 'finish' then
    if v_match.is_completed then
      raise exception 'Match is already completed';
    end if;
    v_elapsed := v_match.live_elapsed_seconds;
    if v_match.live_status = 'live' and v_match.live_started_at is not null then
      v_elapsed := v_elapsed + greatest(
        0,
        floor(extract(epoch from (now() - v_match.live_started_at)))::integer
      );
    end if;
    update public.matches
    set live_status = 'completed',
        live_started_at = null,
        live_elapsed_seconds = v_elapsed,
        is_completed = true,
        updated_at = now()
    where id = p_match_id;

  else
    raise exception 'Invalid live match action';
  end if;

  return query
  select m.live_status, m.live_started_at, m.live_elapsed_seconds, m.is_completed
  from public.matches m
  where m.id = p_match_id;
end;
$$;

revoke execute on function public.set_match_live_state_v211(text, text)
  from public, anon;
grant execute on function public.set_match_live_state_v211(text, text)
  to authenticated;

-- Save score/events while the match is still running or paused.
create or replace function public.save_live_match_progress_v211(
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

  if not exists (
    select 1 from public.matches
    where id = p_match_id
      and is_completed = false
      and live_status in ('live', 'paused')
  ) then
    raise exception 'Match is not live or paused';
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

  select count(*)::integer into goals_a
  from public.match_events
  where match_id = p_match_id
    and (
      (event_type in ('goal', 'penalty_goal') and team = 'A')
      or (event_type = 'own_goal' and team = 'B')
    );

  select count(*)::integer into goals_b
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
      updated_at = now()
  where id = p_match_id;
end;
$$;

revoke execute on function public.save_live_match_progress_v211(text, integer, integer, jsonb)
  from public, anon;
grant execute on function public.save_live_match_progress_v211(text, integer, integer, jsonb)
  to authenticated;

commit;
