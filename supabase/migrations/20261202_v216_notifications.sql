-- Requires v2.12 notifications and v2.15 MVP migrations. No historical backfill.
begin;
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check check (type in (
 'match_created','attendance_reminder','lineup_ready','live_started','match_completed','info',
 'mvp_open','mvp_reminder','mvp_result','match_reminder'));
create or replace function kadro_private.notify_mvp_v216() returns trigger
language plpgsql security definer set search_path='' as $$
declare kind text; heading text; message text;
begin
 if new.mvp_voting_ends_at is null then return new; end if;
 if new.is_completed and new.mvp_voting_ends_at > now() and
    (tg_op = 'INSERT' or old.mvp_voting_ends_at is distinct from new.mvp_voting_ends_at) then
   kind := 'mvp_open'; heading := 'MVP oylaması başladı'; message := '24 saat içinde oyunu kullan.';
 elsif tg_op = 'UPDATE' and new.mvp_finalized and not old.mvp_finalized then
   kind := 'mvp_result'; heading := 'MVP oylaması tamamlandı';
   message := case when new.mvp_player_name is null then 'Kazanan belirlenmedi.' else 'Maçın oyuncusu: ' || new.mvp_player_name end;
 else return new; end if;
 insert into public.notifications(user_id,type,title,body,match_id,dedupe_key)
 select au.user_id,kind,heading,new.title || ' • ' || message,new.id,kind || ':' || new.id || ':' || extract(epoch from new.mvp_voting_ends_at)::text
 from public.app_users au
 on conflict (user_id,dedupe_key) where dedupe_key is not null do nothing;
 return new;
end $$;
revoke all on function kadro_private.notify_mvp_v216() from public,anon,authenticated;
drop trigger if exists v216_notify_mvp on public.matches;
create trigger v216_notify_mvp after insert or update of is_completed,mvp_voting_ends_at,mvp_finalized on public.matches for each row execute function kadro_private.notify_mvp_v216();
create or replace function kadro_private.notify_reminders_v216() returns void
language plpgsql security definer set search_path='' as $$
begin
 insert into public.notifications(user_id,type,title,body,match_id,dedupe_key)
 select au.user_id,'mvp_reminder','MVP oylaması bitmek üzere',m.title || ' • Son bir saat içinde oyunu kullanabilirsin.',m.id,'mvp_reminder:' || m.id || ':' || extract(epoch from m.mvp_voting_ends_at)::text
 from public.matches m cross join public.app_users au
 where m.is_completed and not m.mvp_finalized and m.mvp_voting_ends_at > now() and m.mvp_voting_ends_at <= now() + interval '1 hour'
 and not exists(select 1 from public.match_mvp_votes v where v.match_id=m.id and v.voter_user_id=au.user_id)
 on conflict (user_id,dedupe_key) where dedupe_key is not null do nothing;
 insert into public.notifications(user_id,type,title,body,match_id,dedupe_key)
 select au.user_id,'match_reminder','Maç yaklaşıyor',m.title || ' • Maçın başlamasına en fazla bir saat kaldı.',m.id,'match_reminder:' || m.id || ':' || extract(epoch from m.played_at)::text
 from public.matches m join public.app_users au on au.player_id is not null
 where not m.is_completed and m.live_status = 'not_started' and m.played_at > now() and m.played_at <= now() + interval '1 hour'
 and (exists(select 1 from public.match_players p where p.match_id=m.id and p.player_snapshot_id=au.player_id)
 or exists(select 1 from public.match_attendance a where a.match_id=m.id and a.player_id=au.player_id and a.status='going'))
 on conflict (user_id,dedupe_key) where dedupe_key is not null do nothing;
end $$;
revoke all on function kadro_private.notify_reminders_v216() from public,anon,authenticated;
select cron.schedule('kadro-reminders-v216','*/5 * * * *','select kadro_private.notify_reminders_v216()');
commit;
