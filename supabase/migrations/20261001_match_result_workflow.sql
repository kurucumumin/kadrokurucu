-- KadroKurucu v2.2 - planned match -> completed match workflow
-- Run this once on an EXISTING KadroKurucu Supabase project that already used
-- 20261001_kadrokurucu_initial.sql.

begin;

alter table public.matches
  add column if not exists is_completed boolean;

alter table public.matches
  add column if not exists updated_at timestamptz;

-- Records created by the previous app version were saved from the score form,
-- so they are historical/completed matches even when the score happened to be 0-0.
update public.matches
set is_completed = true
where is_completed is null;

update public.matches
set updated_at = coalesce(created_at, played_at, now())
where updated_at is null;

alter table public.matches
  alter column is_completed set default false;

alter table public.matches
  alter column is_completed set not null;

alter table public.matches
  alter column updated_at set default now();

alter table public.matches
  alter column updated_at set not null;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists matches_set_updated_at on public.matches;
create trigger matches_set_updated_at
before update on public.matches
for each row execute function public.set_updated_at();

create or replace function public.update_match_result(
  p_match_id text,
  p_score_a integer,
  p_score_b integer,
  p_goals jsonb default '{}'::jsonb
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  item record;
  goals_a integer;
  goals_b integer;
begin
  if p_score_a < 0 or p_score_b < 0 then
    raise exception 'Score cannot be negative';
  end if;

  if not exists (select 1 from public.matches where id = p_match_id) then
    raise exception 'Match not found';
  end if;

  update public.match_players
  set goals = 0
  where match_id = p_match_id;

  for item in
    select key, value
    from jsonb_each_text(coalesce(p_goals, '{}'::jsonb))
  loop
    if item.value::integer < 0 then
      raise exception 'Goal count cannot be negative';
    end if;

    update public.match_players
    set goals = item.value::integer
    where match_id = p_match_id
      and player_snapshot_id = item.key::bigint;

    if not found then
      raise exception 'Player % is not part of match %', item.key, p_match_id;
    end if;
  end loop;

  select coalesce(sum(goals), 0)::integer
    into goals_a
  from public.match_players
  where match_id = p_match_id and team = 'A';

  select coalesce(sum(goals), 0)::integer
    into goals_b
  from public.match_players
  where match_id = p_match_id and team = 'B';

  if goals_a > p_score_a then
    raise exception 'Team A player goals exceed match score';
  end if;
  if goals_b > p_score_b then
    raise exception 'Team B player goals exceed match score';
  end if;

  update public.matches
  set score_a = p_score_a,
      score_b = p_score_b,
      is_completed = true
  where id = p_match_id;
end;
$$;

grant execute on function public.update_match_result(text, integer, integer, jsonb)
  to anon, authenticated;

notify pgrst, 'reload schema';

commit;
