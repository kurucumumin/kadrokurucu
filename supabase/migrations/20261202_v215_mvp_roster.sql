begin;
-- Historical results are retained and closed. New matches open for 24 hours.
alter table public.matches add column if not exists mvp_voting_ends_at timestamptz;
alter table public.matches add column if not exists mvp_vote_count integer not null default 0;
alter table public.matches add column if not exists mvp_finalized boolean not null default false;
update public.matches m set mvp_vote_count = (select count(*) from public.match_mvp_votes v where v.match_id=m.id);
create schema if not exists kadro_private;
revoke all on schema kadro_private from public, anon, authenticated;
create or replace function kadro_private.mvp_deadline() returns trigger language plpgsql set search_path='' as $$
begin
  if tg_op='INSERT' then
    if new.is_completed then new.mvp_finalized:=false; new.mvp_voting_ends_at:=now()+interval '24 hours'; new.mvp_player_id:=null; new.mvp_player_name:=null; end if;
  elsif new.is_completed and not old.is_completed then
    new.mvp_finalized:=false; new.mvp_voting_ends_at:=now()+interval '24 hours'; new.mvp_player_id:=null; new.mvp_player_name:=null;
  elsif not new.is_completed then
    new.mvp_voting_ends_at:=null;
  end if;
  return new;
end $$;
drop trigger if exists v215_mvp_deadline on public.matches;
create trigger v215_mvp_deadline before insert or update of is_completed on public.matches for each row execute function kadro_private.mvp_deadline();
-- Voters may be spectators; candidates must be roster members; no self votes.
drop policy if exists mvp_votes_insert_own on public.match_mvp_votes;
drop policy if exists mvp_votes_update_own on public.match_mvp_votes;
drop policy if exists mvp_votes_delete_own on public.match_mvp_votes;
drop policy if exists mvp_votes_select_own_or_staff on public.match_mvp_votes;
create policy mvp_votes_select_own_or_staff on public.match_mvp_votes for select to authenticated using (voter_user_id=(select auth.uid()));
create policy mvp_votes_insert_own on public.match_mvp_votes for insert to authenticated with check (
 voter_user_id=(select auth.uid()) and player_id is distinct from public.current_player_id()
 and exists(select 1 from public.matches m where m.id=match_mvp_votes.match_id and m.is_completed and m.mvp_voting_ends_at>now())
 and exists(select 1 from public.match_players p where p.match_id=match_mvp_votes.match_id and p.player_snapshot_id=match_mvp_votes.player_id));
create policy mvp_votes_update_own on public.match_mvp_votes for update to authenticated using (
 voter_user_id=(select auth.uid()) and exists(select 1 from public.matches m where m.id=match_mvp_votes.match_id and m.is_completed and m.mvp_voting_ends_at>now())) with check (
 voter_user_id=(select auth.uid()) and player_id is distinct from public.current_player_id()
 and exists(select 1 from public.matches m where m.id=match_mvp_votes.match_id and m.is_completed and m.mvp_voting_ends_at>now())
 and exists(select 1 from public.match_players p where p.match_id=match_mvp_votes.match_id and p.player_snapshot_id=match_mvp_votes.player_id));
-- No client deletion or changing the vote's identifying columns.
revoke update, delete on public.match_mvp_votes from authenticated;
-- Upsert sends all columns, so a trigger prevents moving a vote to another match/user.
grant update(match_id,voter_user_id,player_id,updated_at) on public.match_mvp_votes to authenticated;
create or replace function kadro_private.guard_vote() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or new.voter_user_id<>auth.uid() then raise exception 'Vote ownership required'; end if;
 if tg_op='UPDATE' and (new.match_id<>old.match_id or new.voter_user_id<>old.voter_user_id) then raise exception 'Vote identity cannot change'; end if;
 perform 1 from public.matches where id=new.match_id and is_completed for update;
 if not exists(select 1 from public.matches where id=new.match_id and is_completed and mvp_voting_ends_at>clock_timestamp()) then raise exception 'Voting closed'; end if;
 return new;
end $$;
drop trigger if exists v215_guard_vote on public.match_mvp_votes;
create trigger v215_guard_vote before insert or update on public.match_mvp_votes for each row execute function kadro_private.guard_vote();
-- Winner stays NULL until close, including for older clients reading matches directly.
create or replace function kadro_private.refresh_mvp(p_match_id text) returns void language plpgsql security definer set search_path='' as $$
declare deadline timestamptz; winner bigint; winner_name text; total integer; completed boolean;
begin
 select m.mvp_voting_ends_at,m.is_completed into deadline,completed from public.matches m where m.id=p_match_id for update;
 if not found then return; end if;
 select count(*) into total from public.match_mvp_votes v where v.match_id=p_match_id;
 if completed and deadline is not null and deadline<=clock_timestamp() then
   with counts as (select v.player_id,count(*) n from public.match_mvp_votes v join public.match_players mp on mp.match_id=v.match_id and mp.player_snapshot_id=v.player_id where v.match_id=p_match_id group by v.player_id), leaders as (select player_id from counts where n=(select max(n) from counts))
   select case when count(*)=1 then min(player_id) end into winner from leaders;
   select mp.player_name into winner_name from public.match_players mp where mp.match_id=p_match_id and mp.player_snapshot_id=winner limit 1;
 end if;
 if deadline is null then update public.matches set mvp_vote_count=total where id=p_match_id; return; end if;
 update public.matches set mvp_vote_count=total,mvp_player_id=winner,mvp_player_name=winner_name where id=p_match_id;
end $$;
create or replace function kadro_private.vote_changed() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='DELETE' then perform kadro_private.refresh_mvp(old.match_id); else perform kadro_private.refresh_mvp(new.match_id); end if;
 return null;
end $$;
drop trigger if exists match_mvp_votes_recompute on public.match_mvp_votes;
create trigger match_mvp_votes_recompute after insert or update of player_id or delete on public.match_mvp_votes for each row execute function kadro_private.vote_changed();
-- Cron finalizes even when nobody has the app open. A tie stays without winner.
create or replace function kadro_private.finalize_mvp() returns void language plpgsql security definer set search_path='' as $$
declare mid text;
begin
 for mid in select id from public.matches where is_completed and mvp_voting_ends_at<=clock_timestamp() and not mvp_finalized for update loop
  perform kadro_private.refresh_mvp(mid);
  update public.matches set mvp_finalized=true where id=mid;
 end loop;
end $$;
revoke all on all functions in schema kadro_private from public, anon, authenticated;
create extension if not exists pg_cron;
select cron.schedule('kadro-mvp-finalize-v215','* * * * *','select kadro_private.finalize_mvp()');
commit;
