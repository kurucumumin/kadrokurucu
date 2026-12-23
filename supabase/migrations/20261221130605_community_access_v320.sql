-- Requires the complete 3.1.1 schema (including checks/apply_v*.sql).
-- One transaction. Refuse ambiguous legacy ownership rather than guessing a regular user.
begin;
set local lock_timeout = '8s';
lock table public.app_users, public.communities, public.community_members in share row exclusive mode;

create table kadro_private.profiles_v320 (
 user_id uuid primary key references auth.users on delete cascade,
 first_name text not null check (length(trim(first_name)) between 1 and 40),
 last_name text not null check (length(trim(last_name)) between 1 and 40),
 sport text not null references public.sports(code),
 position_code text not null check(length(position_code) between 1 and 30)
);
create table kadro_private.requests_v320 (
 community_id uuid references public.communities on delete cascade,
 user_id uuid references auth.users on delete cascade,
 requested_at timestamptz not null default now(),
 primary key(community_id,user_id)
);
create index requests_by_user_v320 on kadro_private.requests_v320(user_id);
alter table kadro_private.profiles_v320 enable row level security;
alter table kadro_private.requests_v320 enable row level security;
revoke all on kadro_private.profiles_v320, kadro_private.requests_v320 from public, anon, authenticated;

alter table public.communities add column discoverable boolean not null default false;
-- Deleting an account must never cascade through another member's games.
alter table public.communities drop constraint communities_owner_id_fkey,
 alter column owner_id drop not null,
 add foreign key(owner_id) references auth.users(id) on delete set null;
alter table public.community_members
 add column role text not null default 'player' check(role in ('player','organizer','admin')),
 add column player_id bigint unique references public.players(id) on delete set null;
insert into public.community_members(community_id,user_id,role)
 select id,owner_id,'admin' from public.communities
 on conflict(community_id,user_id) do update set role='admin';

-- Carry every existing account, including unlinked spectators, into the private legacy group.
do $$
declare legacy uuid; administrator uuid;
begin
 select user_id into administrator from public.app_users where role='admin' order by created_at,user_id limit 1;
 if administrator is null and exists(select from public.app_users) then
  raise exception 'Select an existing admin for the legacy community before migration';
 end if;
 insert into public.communities(name,owner_id) values('KadroKurucu',administrator) returning id into legacy;
 insert into public.community_members(community_id,user_id,role,player_id)
 select legacy,user_id,role,player_id from public.app_users;
 perform set_config('kadro.legacy_id',legacy::text,true);
end $$;

-- One authoritative selection per request. A client header is never proof of membership.
create function kadro_private.active_v320() returns uuid language sql stable security definer set search_path='' as $$
 select cm.community_id from public.community_members cm
 join kadro_private.profiles_v320 p on p.user_id=cm.user_id
 where cm.user_id=auth.uid() and cm.community_id =
 (nullif(current_setting('request.headers',true),'')::jsonb ->> 'x-community-id')::uuid
$$;
grant usage on schema kadro_private to authenticated;
revoke all on function kadro_private.active_v320() from public,anon;
grant execute on function kadro_private.active_v320() to authenticated;

do $$
declare t text;
begin
 foreach t in array array['players','matches','court_matches','team_fund_pools','team_fund_items','team_fund_entries','notifications'] loop
   execute format('alter table public.%I add column community_id uuid not null default %L references public.communities(id) on delete restrict',t,current_setting('kadro.legacy_id'));
   execute format('alter table public.%I alter column community_id set default kadro_private.active_v320()',t);
   execute format('create index on public.%I(community_id)',t);
   execute format('alter table public.%I enable row level security',t);
   if t<>'notifications' then
    execute format('create policy selected_community_v320 on public.%I as restrictive for all to authenticated using (community_id=(select kadro_private.active_v320())) with check (community_id=(select kadro_private.active_v320()))',t);
   end if;
 end loop;
end $$;
drop index public.players_name_unique_ci;
drop index public.players_auth_user_id_unique;
create unique index players_name_unique_ci on public.players(community_id,lower(btrim(name)));
create unique index players_auth_user_id_unique on public.players(community_id,auth_user_id) where auth_user_id is not null;
revoke all on public.players,public.matches,public.match_players,public.match_events,public.match_attendance from anon;
revoke update on public.app_users from authenticated;
drop policy app_users_admin_update on public.app_users;
alter policy app_users_select_own_or_admin on public.app_users using(user_id=(select auth.uid()));
-- Direct staff edits cannot replace the identity attached to a player.
revoke insert,update on public.players from authenticated;
grant insert(name,position,rating,football_enabled),update(name,position,rating,football_enabled) on public.players to authenticated;

create or replace function public.current_player_id() returns bigint language sql stable security definer set search_path='' as $$
 select player_id from public.community_members where user_id=auth.uid() and community_id=kadro_private.active_v320()
$$;
create or replace function public.is_kadro_staff() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from public.community_members where user_id=auth.uid() and community_id=kadro_private.active_v320() and role in ('admin','organizer'))
$$;
create or replace function public.is_kadro_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from public.community_members where user_id=auth.uid() and community_id=kadro_private.active_v320() and role='admin')
$$;

-- Child rows inherit the selected group's visibility through the parent table's RLS.
do $$
declare t text; predicate text;
begin
 foreach t in array array['match_players','match_events','match_attendance','match_edit_history','match_mvp_votes','content_reports','player_invites','player_sports','player_bio_v311','player_skills_v311','court_mvp_votes'] loop
   predicate := case
    when t='court_mvp_votes' then 'exists(select from public.court_matches c where c.id=match_id)'
    when t like 'player_%' then 'exists(select from public.players p where p.id=player_id)'
    else 'exists(select from public.matches m where m.id=match_id)'
   end;
   execute format('alter table public.%I enable row level security',t);
   execute format('create policy via_parent_v320 on public.%I as restrictive for all to authenticated using (%s) with check (%s)',t,predicate,predicate);
 end loop;
end $$;
create policy attendance_player_v320 on public.match_attendance as restrictive for all to authenticated
 using(true) with check(exists(select from public.players p where p.id=player_id));
create policy roster_player_v320 on public.match_players as restrictive for insert to authenticated
 with check(exists(select from public.players p where p.id=player_snapshot_id));
create policy roster_update_v320 on public.match_players as restrictive for update to authenticated
 using(true) with check(player_id is null or exists(select from public.players p where p.id=player_id));
create policy selected_leagues_v320 on public.leagues as restrictive for all to authenticated
 using(community_id=(select kadro_private.active_v320())) with check(community_id=(select kadro_private.active_v320()));

-- Separate TRY/EUR balances per community, preserving the original ledger.
alter table public.team_fund_entries drop constraint team_fund_entries_currency_fkey;
alter table public.team_fund_items drop constraint team_fund_items_currency_fkey;
alter table public.team_fund_pools drop constraint team_fund_pools_pkey, add primary key(community_id,currency);
alter table public.team_fund_entries add foreign key(community_id,currency) references public.team_fund_pools;
alter table public.team_fund_items add foreign key(community_id,currency) references public.team_fund_pools;
insert into public.team_fund_pools(community_id,currency)
 select id,currency from public.communities cross join (values('TRY'),('EUR')) as c(currency) on conflict do nothing;
revoke insert on public.communities from authenticated;
revoke insert(name) on public.communities from authenticated;
drop policy community_create on public.communities;
revoke execute on function public.community_join_v300(uuid),public.community_invite_v300(uuid) from authenticated,anon,public;

alter table kadro_private.profiles_v320 add foreign key(sport,position_code) references public.sport_positions(sport_code,code);

-- This is the only entry point for membership changes. Never trust a caller's role.
create function kadro_private.portal_v320(op text, args jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 me uuid:=auth.uid(); gid uuid:=(args->>'group_id')::uuid;
 target uuid:=(args->>'user_id')::uuid; profile jsonb; token uuid;
begin
 if me is null then raise exception 'Sign in required'; end if;
 if op='profile' then
   insert into kadro_private.profiles_v320(user_id,first_name,last_name,sport,position_code)
   values(me,trim(args->>'first_name'),trim(args->>'last_name'),args->>'sport',args->>'position_code')
   on conflict(user_id) do update set first_name=excluded.first_name,last_name=excluded.last_name,
     sport=excluded.sport,position_code=excluded.position_code;
 end if;
 select to_jsonb(p)-'user_id' into profile from kadro_private.profiles_v320 p where p.user_id=me;
 if profile is null then
   if op<>'home' then raise exception 'Complete profile'; end if;
   return jsonb_build_object('profile',null);
 end if;
 if op='create' then
   insert into public.communities(name,owner_id,discoverable)
   values(btrim(args->>'name'),me,coalesce((args->>'listed')::boolean,false)) returning id into gid;
   insert into public.community_members(community_id,user_id,role) values(gid,me,'admin');
   insert into public.team_fund_pools(community_id,currency) values(gid,'TRY'),(gid,'EUR');
 elsif op='join' then
   delete from kadro_private.community_invites_v300 i where i.code=(args->>'code')::uuid and i.expires_at>clock_timestamp()
    and not exists(select from public.community_members m where m.community_id=i.community_id and m.user_id=me)
    returning community_id into gid;
   if not found then raise exception 'Invalid invitation'; end if;
   insert into public.community_members(community_id,user_id) values(gid,me) on conflict do nothing;
   delete from kadro_private.requests_v320 where community_id=gid and user_id=me;
 elsif op='request' then
   perform 1 from public.communities where id=gid and discoverable for update;
   if not found or exists(select from public.community_members where community_id=gid and user_id=me) then raise exception 'Not available'; end if;
   insert into kadro_private.requests_v320(community_id,user_id) values(gid,me) on conflict do nothing;
 elsif op='cancel' then
   delete from kadro_private.requests_v320 where community_id=gid and user_id=me;
 elsif op in ('invite','listed','approve','reject','role','transfer') then
   perform 1 from public.communities where id=gid for update;
   perform 1 from public.community_members where community_id=gid and user_id=me and role='admin' for update;
   if not found then raise exception 'Admin required'; end if;
   if op='invite' then
     insert into kadro_private.community_invites_v300(community_id) values(gid) returning code into token;
     return jsonb_build_object('code',token);
   elsif op='listed' then
     update public.communities set discoverable=(args->>'listed')::boolean where id=gid;
   elsif op='role' then
     if target=me or exists(select from public.communities where id=gid and owner_id=target) then raise exception 'Cannot change owner or self'; end if;
     update public.community_members set role=args->>'role' where community_id=gid and user_id=target;
     if not found then raise exception 'Member not found'; end if;
   elsif op='transfer' then
     if not exists(select from public.communities where id=gid and owner_id=me) then raise exception 'Owner required'; end if;
     update public.community_members set role='admin' where community_id=gid and user_id=target;
     if not found then raise exception 'Member not found'; end if;
     update public.communities set owner_id=target where id=gid;
   else
     delete from kadro_private.requests_v320 where community_id=gid and user_id=target;
     if not found then raise exception 'Request no longer pending'; end if;
     if op='approve' then
       insert into public.community_members(community_id,user_id) values(gid,target) on conflict do nothing;
     end if;
   end if;
 elsif op='members' then
   gid:=kadro_private.active_v320();
   if gid is null then raise exception 'Choose community'; end if;
   return jsonb_build_object('members',(
     select jsonb_agg(jsonb_build_object('user_id',cm.user_id,'role',cm.role,'player_id',cm.player_id,
        'display_name',coalesce(p.first_name||' '||p.last_name,pl.name,'Üye'),
        'owner',c.owner_id=cm.user_id) order by cm.user_id)
     from public.community_members cm join public.communities c on c.id=cm.community_id
     left join kadro_private.profiles_v320 p on p.user_id=cm.user_id
     left join public.players pl on pl.id=cm.player_id
     where cm.community_id=gid and (cm.user_id=me or public.is_kadro_admin())
   ));
 elsif op not in ('home','profile') then raise exception 'Unknown operation';
 end if;
 return jsonb_build_object('profile',profile,'selected',case when op in ('join','create') then gid end,
   'groups',coalesce((
     select jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'listed',c.discoverable,
       'role',cm.role,'owner',c.owner_id=me,'pending',r.user_id is not null) order by c.name,c.id)
     from public.communities c left join public.community_members cm on cm.community_id=c.id and cm.user_id=me
     left join kadro_private.requests_v320 r on r.community_id=c.id and r.user_id=me
     where c.discoverable or cm.user_id is not null or r.user_id is not null
   ),'[]'::jsonb),
   'requests',coalesce((
     select jsonb_agg(jsonb_build_object('group_id',r.community_id,'user_id',r.user_id,
       'name',p.first_name||' '||p.last_name,'sport',p.sport,'position',s.label) order by r.requested_at)
     from kadro_private.requests_v320 r join public.community_members cm on cm.community_id=r.community_id
     join kadro_private.profiles_v320 p on p.user_id=r.user_id
     join public.sport_positions s on s.sport_code=p.sport and s.code=p.position_code
     where cm.user_id=me and cm.role='admin'
   ),'[]'::jsonb));
end $$;
create function public.community_portal_v320(op text,args jsonb default '{}') returns jsonb
 language sql security invoker set search_path='' as $$ select kadro_private.portal_v320(op,args) $$;
revoke all on function kadro_private.portal_v320(text,jsonb), public.community_portal_v320(text,jsonb) from public,anon;
grant execute on function kadro_private.portal_v320(text,jsonb), public.community_portal_v320(text,jsonb) to authenticated;

-- Do not lose a community on owner account deletion. Prefer an existing administrator.
create function kadro_private.succeed_owner_v320() returns trigger language plpgsql security definer set search_path='' as $$
declare g uuid; successor uuid; pid bigint;
begin
 -- An account can now have one different player in each community.
 -- Remove the linked personal records inside the same transaction as Auth.
 for pid in select player_id from public.community_members where user_id=old.id and player_id is not null loop
  update public.match_players set player_name='Silinmiş Oyuncu' where player_snapshot_id=pid;
  update public.match_events set player_name='Silinmiş Oyuncu' where player_snapshot_id=pid;
  update public.match_events set assist_player_name='Silinmiş Oyuncu' where assist_player_snapshot_id=pid;
  update public.match_events set related_player_name='Silinmiş Oyuncu' where related_player_snapshot_id=pid;
  update public.matches set mvp_player_id=null,mvp_player_name=null where mvp_player_id=pid;
  update public.court_matches m set
   roster_a=(select jsonb_agg(case when x->>'id'=pid::text then x||'{"name":"Silinmiş Oyuncu"}' else x end order by ord)
    from jsonb_array_elements(m.roster_a) with ordinality t(x,ord)),
   roster_b=(select jsonb_agg(case when x->>'id'=pid::text then x||'{"name":"Silinmiş Oyuncu"}' else x end order by ord)
    from jsonb_array_elements(m.roster_b) with ordinality t(x,ord))
  where exists(select from jsonb_array_elements(m.roster_a||m.roster_b) x where x->>'id'=pid::text);
  delete from public.players where id=pid;
 end loop;
 for g in select id from public.communities where owner_id=old.id order by id for update loop
  select user_id into successor from public.community_members where community_id=g and user_id<>old.id
   and role='admin' order by user_id limit 1;
  update public.community_members set role='admin' where community_id=g and user_id=successor;
  update public.communities set owner_id=successor,
    discoverable=case when successor is null then false else discoverable end where id=g;
  if successor is null then delete from kadro_private.community_invites_v300 where community_id=g; end if;
 end loop;
 return old;
end $$;
revoke all on function kadro_private.succeed_owner_v320() from public,anon,authenticated;
create trigger group_succession_v320 before delete on auth.users for each row execute function kadro_private.succeed_owner_v320();

-- Realtime connections have no request header. Validate the recipient independently.
alter table public.notifications alter column community_id drop default;
create function kadro_private.notification_group_v320() returns trigger language plpgsql security definer set search_path='' as $$
begin
 select m.community_id into new.community_id from public.matches m join public.community_members cm
 on cm.community_id=m.community_id where m.id=new.match_id and cm.user_id=new.user_id;
 if not found then return null; end if;
 return new;
end $$;
revoke all on function kadro_private.notification_group_v320() from public,anon,authenticated;
create trigger notification_group_v320 before insert on public.notifications for each row execute function kadro_private.notification_group_v320();
create function kadro_private.receives_v320(gid uuid) returns boolean
 language sql stable security definer set search_path='' as $$
 select exists(select from public.community_members cm join kadro_private.profiles_v320 p on p.user_id=cm.user_id
 where cm.user_id=auth.uid() and cm.community_id=gid)
$$;
revoke all on function kadro_private.receives_v320(uuid) from public,anon;
grant execute on function kadro_private.receives_v320(uuid) to authenticated;
create policy notification_membership_v320 on public.notifications as restrictive for all to authenticated
 using(kadro_private.receives_v320(community_id)
   and (nullif(current_setting('request.headers',true),'') is null or community_id=(select kadro_private.active_v320())))
 with check(community_id=(select kadro_private.active_v320()));
revoke update on public.notifications from authenticated;
grant update(read_at) on public.notifications to authenticated;

-- Restrict protected clips to members of the match's group.
create function kadro_private.video_access_v320(path text, staff boolean) returns boolean
 language sql stable security definer set search_path='' as $$
 select exists(select from public.matches m join public.community_members cm on cm.community_id=m.community_id
  join kadro_private.profiles_v320 p on p.user_id=cm.user_id
  where m.id=split_part(path,'/',1) and cm.user_id=auth.uid() and (not staff or cm.role in ('admin','organizer')))
$$;
revoke all on function kadro_private.video_access_v320(text,boolean) from public,anon;
grant execute on function kadro_private.video_access_v320(text,boolean) to authenticated;
create policy goal_video_group_v320 on storage.objects as restrictive for all to authenticated
 using(bucket_id<>'goal-videos' or kadro_private.video_access_v320(name,false))
 with check(bucket_id<>'goal-videos' or kadro_private.video_access_v320(name,false));
create policy goal_video_edit_v320 on storage.objects as restrictive for update to authenticated
 using(bucket_id<>'goal-videos' or owner_id=auth.uid()::text or kadro_private.video_access_v320(name,true))
 with check(bucket_id<>'goal-videos' or owner_id=auth.uid()::text or kadro_private.video_access_v320(name,true));
create policy goal_video_remove_v320 on storage.objects as restrictive for delete to authenticated
 using(bucket_id<>'goal-videos' or owner_id=auth.uid()::text or kadro_private.video_access_v320(name,true));
create policy goal_video_insert_v320 on storage.objects as restrictive for insert to authenticated
 with check(bucket_id<>'goal-videos' or kadro_private.video_access_v320(name,true) or
   exists(select from public.match_players mp where mp.match_id=split_part(name,'/',1) and mp.player_snapshot_id=public.current_player_id()));

-- Keep the existing RPC signatures and privileges. Privileged readers and triggers
-- must constrain their queries explicitly, since they run outside ordinary RLS.
CREATE OR REPLACE FUNCTION public.notify_match_created_v212()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into public.notifications (
    user_id, type, title, body, match_id, dedupe_key
  )
  select
    au.user_id,
    'match_created',
    'Yeni maç planlandı',
    'Maçlar ekranından katılımını bildir.' ||
      case when coalesce(new.venue, '') = '' then '' else ' • ' || new.venue end,
    new.id,
    'match_created:' || new.id
  from public.community_members au
  where au.community_id=new.community_id and au.player_id is not null
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.notify_match_state_v212()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_type text;
  v_title text;
  v_body text;
  v_key text;
begin
  v_type := null;

  if coalesce(old.formation_id, '') = '' and coalesce(new.formation_id, '') <> '' then
    v_type := 'lineup_ready';
    v_title := 'Kadro hazır';
    v_body := new.title || ' için takımlar oluşturuldu.';
    v_key := 'lineup_ready:' || new.id;
  elsif old.live_status is distinct from new.live_status and new.live_status = 'live' then
    v_type := 'live_started';
    v_title := 'Maç başladı';
    v_body := new.title || ' şu anda canlı.';
    v_key := 'live_started:' || new.id;
  elsif old.is_completed = false and new.is_completed = true then
    v_type := 'match_completed';
    v_title := 'Maç tamamlandı';
    v_body := new.title || ' • Sonuç ' || new.score_a || ' - ' || new.score_b;
    v_key := 'match_completed:' || new.id;
  end if;

  if v_type is not null then
    insert into public.notifications (
      user_id, type, title, body, match_id, dedupe_key
    )
    select distinct
      au.user_id,
      v_type,
      v_title,
      v_body,
      new.id,
      v_key
    from public.community_members au
    join public.match_players mp
      on mp.player_snapshot_id = au.player_id
     and mp.match_id = new.id
    where au.community_id=new.community_id and au.player_id is not null
    on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
  end if;

  return new;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.send_attendance_reminder_v212(p_match_id text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_match public.matches%rowtype;
  inserted_count integer := 0;
begin
  if auth.uid() is null or not public.is_kadro_staff() then
    raise exception 'Organizer or admin role required';
  end if;

  select * into v_match
  from public.matches
  where id = p_match_id and community_id=kadro_private.active_v320();

  if not found then
    raise exception 'Match not found';
  end if;

  insert into public.notifications (
    user_id, type, title, body, match_id, dedupe_key
  )
  select
    au.user_id,
    'attendance_reminder',
    'Katılımını bildir',
    v_match.title || ' için katılım durumunu henüz kesinleştirmedin.',
    v_match.id,
    'attendance_reminder:' || v_match.id
  from public.community_members au
  left join public.match_attendance ma
    on ma.player_id = au.player_id
   and ma.match_id = v_match.id
  where au.community_id=v_match.community_id and au.player_id is not null
    and (ma.status is null or ma.status = 'maybe')
  on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;

  get diagnostics inserted_count = row_count;
  return inserted_count;
end;
$function$
;

CREATE OR REPLACE FUNCTION kadro_private.notify_mvp_v216()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 from public.community_members au where au.community_id=new.community_id
 on conflict (user_id,dedupe_key) where dedupe_key is not null do nothing;
 return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.redeem_player_invite_v213(p_code text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_invite public.player_invites%rowtype;
  v_current_player bigint;
begin
  if v_user is null then
    raise exception 'Authentication required';
  end if;

  select au.player_id into v_current_player
  from public.community_members au
  where au.user_id = v_user and au.community_id=kadro_private.active_v320();

  if v_current_player is not null then
    raise exception 'This account is already linked to a player';
  end if;

  select * into v_invite
  from public.player_invites i
  where upper(i.code) = upper(btrim(p_code))
    and i.used_at is null
    and i.expires_at > now()
  for update;

  if not found then
    raise exception 'Invite code is invalid, expired or already used';
  end if;

  if exists (
    select 1 from public.players p
    where p.id = v_invite.player_id
      and p.auth_user_id is not null
  ) then
    raise exception 'Player is already linked to another account';
  end if;

  update public.players
  set auth_user_id = v_user
  where id = v_invite.player_id and community_id=kadro_private.active_v320()
    and auth_user_id is null;

  if not found then
    raise exception 'Player could not be linked';
  end if;

  update public.community_members
  set player_id = v_invite.player_id
  where user_id = v_user and community_id=kadro_private.active_v320();

  update public.player_invites
  set used_at = now(), used_by = v_user
  where id = v_invite.id;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.block_goal_video_uploader_v214(p_video_path text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO '', 'storage'
AS $function$
declare
  v_me uuid := (select auth.uid());
  v_owner_text text;
  v_owner uuid;
  v_name text := 'Kullanıcı';
begin
  if v_me is null or not exists(select from public.matches where id=split_part(p_video_path,'/',1) and community_id=kadro_private.active_v320()) then
    raise exception 'Authentication required';
  end if;

  select o.owner_id into v_owner_text
  from storage.objects o
  where o.bucket_id = 'goal-videos'
    and o.name = p_video_path
  limit 1;

  if v_owner_text is null or btrim(v_owner_text) = '' then
    raise exception 'Video uploader could not be resolved';
  end if;

  begin
    v_owner := v_owner_text::uuid;
  exception when invalid_text_representation then
    raise exception 'Video uploader is invalid';
  end;

  if v_owner = v_me then
    raise exception 'You cannot block yourself';
  end if;

  select coalesce(nullif(p.name, ''), 'Kullanıcı') into v_name
  from public.community_members au
  left join public.players p on p.id = au.player_id
  where au.user_id = v_owner and au.community_id=kadro_private.active_v320()
  limit 1;

  insert into public.blocked_users(
    blocker_user_id, blocked_user_id, blocked_user_name
  ) values (
    v_me, v_owner, coalesce(v_name, 'Kullanıcı')
  )
  on conflict (blocker_user_id, blocked_user_id) do nothing;

  return coalesce(v_name, 'Kullanıcı');
end;
$function$
;

CREATE OR REPLACE FUNCTION kadro_private.notify_reminders_v216()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 insert into public.notifications(user_id,type,title,body,match_id,dedupe_key)
 select au.user_id,'mvp_reminder','MVP oylaması bitmek üzere',m.title || ' • Son bir saat içinde oyunu kullanabilirsin.',m.id,'mvp_reminder:' || m.id || ':' || extract(epoch from m.mvp_voting_ends_at)::text
 from public.matches m join public.community_members au on au.community_id=m.community_id
 where m.is_completed and not m.mvp_finalized and m.mvp_voting_ends_at > now() and m.mvp_voting_ends_at <= now() + interval '1 hour'
 and not exists(select 1 from public.match_mvp_votes v where v.match_id=m.id and v.voter_user_id=au.user_id)
 on conflict (user_id,dedupe_key) where dedupe_key is not null do nothing;
 insert into public.notifications(user_id,type,title,body,match_id,dedupe_key)
 select au.user_id,'match_reminder','Maç yaklaşıyor',m.title || ' • Maçın başlamasına en fazla bir saat kaldı.',m.id,'match_reminder:' || m.id || ':' || extract(epoch from m.played_at)::text
 from public.matches m join public.community_members au on au.community_id=m.community_id and au.player_id is not null
 where not m.is_completed and m.live_status = 'not_started' and m.played_at > now() and m.played_at <= now() + interval '1 hour'
 and (exists(select 1 from public.match_players p where p.match_id=m.id and p.player_snapshot_id=au.player_id)
 or exists(select 1 from public.match_attendance a where a.match_id=m.id and a.player_id=au.player_id and a.status='going'))
 on conflict (user_id,dedupe_key) where dedupe_key is not null do nothing;
end $function$
;

CREATE OR REPLACE FUNCTION public.create_player_invite_v213(p_player_id bigint)
 RETURNS TABLE(code text, player_id bigint, player_name text, expires_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_name text;
  v_code text;
  v_expires timestamptz := now() + interval '7 days';
begin
  if v_user is null or not public.is_kadro_staff() then
    raise exception 'Organizer or admin role required';
  end if;

  select p.name into v_name
  from public.players p
  where p.id = p_player_id and p.community_id=kadro_private.active_v320()
    and p.auth_user_id is null;

  if v_name is null then
    raise exception 'Player not found or already linked to an account';
  end if;

  update public.player_invites i
  set expires_at = now()
  where i.player_id = p_player_id
    and i.used_at is null
    and i.expires_at > now();

  loop
    v_code := 'KADRO-' || upper(replace(gen_random_uuid()::text, '-', ''));
    exit when not exists (select 1 from public.player_invites i where i.code = v_code);
  end loop;

  insert into public.player_invites(
    code, player_id, player_name, created_by, expires_at
  ) values (
    v_code, p_player_id, v_name, v_user, v_expires
  );

  return query select v_code, p_player_id, v_name, v_expires;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.redeem_player_invite_v2201(p_code text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  me uuid := auth.uid();
  n integer;
  t timestamptz := clock_timestamp();
BEGIN
  IF me IS NULL THEN RETURN 'invalid'; END IF;
  -- Lock account first; serialize attempts and account linking.
  PERFORM 1 FROM public.community_members WHERE user_id=me AND community_id=kadro_private.active_v320() AND player_id IS NULL FOR UPDATE;
  IF NOT FOUND THEN RETURN 'invalid'; END IF;
  INSERT INTO kadro_private.invite_attempts_v2201 AS a (user_id,window_start,attempts)
  VALUES (me,t,1)
  ON CONFLICT (user_id) DO UPDATE SET
    attempts=CASE WHEN a.window_start <= t-interval '15 minutes' THEN 1 ELSE least(a.attempts+1,6) END,
    window_start=CASE WHEN a.window_start <= t-interval '15 minutes' THEN t ELSE a.window_start END
  RETURNING attempts INTO n;
  IF n>5 THEN RETURN 'limited'; END IF;
  IF p_code IS NULL OR length(p_code)>64 THEN RETURN 'invalid'; END IF;
  -- Return status rather than raise so failed attempt counters commit.
  BEGIN
    PERFORM public.redeem_player_invite_v213(p_code);
  EXCEPTION WHEN raise_exception OR unique_violation THEN
    RETURN 'invalid';
  END;
  DELETE FROM kadro_private.invite_attempts_v2201 WHERE user_id=me;
  RETURN 'ok';
END $function$
;

CREATE OR REPLACE FUNCTION public.court_mvp_result_v300(p_match uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE m public.court_matches%rowtype; winner bigint; total bigint;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
 SELECT * INTO STRICT m FROM public.court_matches WHERE id=p_match AND community_id=kadro_private.active_v320();
 IF m.completed_at IS NULL OR m.status<>'completed' THEN RETURN jsonb_build_object('state','unavailable'); END IF;
 IF clock_timestamp()<m.completed_at+interval '24 hours' THEN RETURN jsonb_build_object('state','open','deadline',m.completed_at+interval '24 hours'); END IF;
 WITH counts AS (SELECT player_id,count(*) n FROM public.court_mvp_votes WHERE match_id=p_match GROUP BY player_id), leaders AS (SELECT player_id FROM counts WHERE n=(SELECT max(n) FROM counts)) SELECT CASE WHEN count(*)=1 THEN min(player_id) END INTO winner FROM leaders;
 SELECT count(*) INTO total FROM public.court_mvp_votes WHERE match_id=p_match;
 RETURN jsonb_build_object('state','closed','winner',winner,'votes',total);
END; $function$
;

CREATE OR REPLACE FUNCTION public.football_mvp_admin_report_v3013(p_match_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
DECLARE result jsonb;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT public.is_kadro_admin() THEN
    RAISE EXCEPTION 'Admin role required' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.matches m WHERE m.id = p_match_id AND m.is_completed) THEN
    RAISE EXCEPTION 'Completed football match required';
  END IF;
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'player_id', v.player_id,
    'voter_name', COALESCE(NULLIF(btrim(p.name), ''), u.display_name, 'Bilinmeyen hesap'),
    'is_own', v.voter_user_id = (SELECT auth.uid())
  ) ORDER BY v.player_id, p.name NULLS LAST, u.display_name NULLS LAST, v.voter_user_id), '[]'::jsonb)
  INTO result
  FROM public.match_mvp_votes v
  LEFT JOIN jsonb_to_recordset(public.community_portal_v320('members')->'members') as u(user_id uuid,display_name text,player_id bigint) ON u.user_id = v.voter_user_id
  LEFT JOIN public.players p ON p.id = u.player_id
  WHERE v.match_id = p_match_id;
  RETURN result;
END;
$function$
;

CREATE OR REPLACE FUNCTION kadro_private.apply_team_fund_entry_v302()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE pool public.team_fund_pools%rowtype; item public.team_fund_items%rowtype;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) OR NEW.created_by IS DISTINCT FROM auth.uid() THEN
   RAISE EXCEPTION 'Organizer required';
 END IF;
 SELECT * INTO STRICT pool FROM public.team_fund_pools WHERE community_id=NEW.community_id AND currency=NEW.currency FOR UPDATE;
 IF NEW.kind='contribution' THEN
   UPDATE public.team_fund_pools SET collected_cents=collected_cents+NEW.amount_cents WHERE community_id=NEW.community_id AND currency=NEW.currency;
 ELSIF NEW.kind='purchase' THEN
   SELECT * INTO STRICT item FROM public.team_fund_items WHERE community_id=NEW.community_id AND id=NEW.item_id FOR UPDATE;
   IF item.currency<>NEW.currency OR item.purchased_at IS NOT NULL THEN RAISE EXCEPTION 'Invalid or already purchased item'; END IF;
   IF NEW.amount_cents>pool.collected_cents-pool.spent_cents THEN RAISE EXCEPTION 'FUND_INSUFFICIENT'; END IF;
   UPDATE public.team_fund_items SET purchased_cents=NEW.amount_cents,purchased_at=now() WHERE community_id=NEW.community_id AND id=NEW.item_id;
   UPDATE public.team_fund_pools SET spent_cents=spent_cents+NEW.amount_cents WHERE community_id=NEW.community_id AND currency=NEW.currency;
 ELSE RAISE EXCEPTION 'Invalid fund entry';
 END IF;
 RETURN NEW;
END; $function$
;

CREATE OR REPLACE FUNCTION kadro_prediction_private.prediction_v311(p_match_id text, p_team text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE m public.matches%rowtype; u uuid := auth.uid(); opened boolean; a_count bigint; b_count bigint; mine text;
BEGIN
 IF u IS NULL OR NOT EXISTS(SELECT 1 FROM public.app_users WHERE user_id=u) THEN RAISE EXCEPTION 'Sign in required'; END IF;
 -- Serialize against the existing match start/update path; reads need no write lock.
 IF p_team IS NOT NULL THEN
   SELECT * INTO m FROM public.matches WHERE id=p_match_id AND community_id=kadro_private.active_v320() FOR UPDATE;
 ELSE
   SELECT * INTO m FROM public.matches WHERE id=p_match_id AND community_id=kadro_private.active_v320();
 END IF;
 IF NOT FOUND THEN RAISE EXCEPTION 'Match not found'; END IF;
 opened := NOT m.is_completed AND m.live_status='not_started' AND m.live_started_at IS NULL AND m.live_elapsed_seconds=0 AND m.played_at>clock_timestamp()
  AND EXISTS(SELECT 1 FROM public.match_players WHERE match_id=p_match_id AND team='A')
  AND EXISTS(SELECT 1 FROM public.match_players WHERE match_id=p_match_id AND team='B');
 IF p_team IS NOT NULL THEN
   IF p_team NOT IN ('A','B') OR NOT coalesce(opened,false) THEN RAISE EXCEPTION 'Voting is closed'; END IF;
   INSERT INTO kadro_prediction_private.match_predictions_v311(match_id,user_id,team) VALUES(p_match_id,u,p_team)
   ON CONFLICT(match_id,user_id) DO UPDATE SET team=excluded.team;
 END IF;
 SELECT count(*) FILTER(WHERE team='A'),count(*) FILTER(WHERE team='B'),max(team) FILTER(WHERE user_id=u)
 INTO a_count,b_count,mine FROM kadro_prediction_private.match_predictions_v311 WHERE match_id=p_match_id;
 RETURN jsonb_build_object('a',a_count,'b',b_count,'mine',mine,'open',coalesce(opened,false));
END; $function$
;

-- Keep account deletion available before onboarding, even for a user without a current group.
create function kadro_private.owned_paths_v320() returns table(path text)
 language sql stable security definer set search_path='' as $$
 select name::text from storage.objects where bucket_id='goal-videos'
 and auth.uid() is not null and owner_id=auth.uid()::text
$$;
revoke all on function kadro_private.owned_paths_v320() from public,anon;
grant execute on function kadro_private.owned_paths_v320() to authenticated;
create or replace function public.my_goal_video_paths_for_account_delete_v214() returns table(path text)
 language sql stable security invoker set search_path='' as $$ select * from kadro_private.owned_paths_v320() $$;

commit;
