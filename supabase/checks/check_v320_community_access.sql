-- Run after the v3.2.0 migration in a disposable PostgreSQL / Supabase test database.
-- All fixtures are rolled back. Never run in production.
begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
begin
 insert into auth.users(id,email) values(a,a||'@example.test'),(b,b||'@example.test'),(c,c||'@example.test');
 perform set_config('test.admin',a::text,true);
 perform set_config('test.member',b::text,true);
 perform set_config('test.other',c::text,true);
end $$;
set local role authenticated;
do $$
declare
 a text:=current_setting('test.admin'); b text:=current_setting('test.member'); c text:=current_setting('test.other');
 g text; h text; invite text; player_code text; member_id bigint; j jsonb;
 profile jsonb:='{"first_name":"Test","last_name":"Kullanıcı","sport":"football","position_code":"midfield"}';
begin
 perform set_config('request.jwt.claim.sub',a,true);
 assert community_portal_v320('home')->'profile'='null'::jsonb;
 begin
  perform community_portal_v320('create','{"name":"Incomplete"}');
  raise exception 'Incomplete profile was allowed' using errcode='XX000';
 exception when raise_exception then null; end;
 perform community_portal_v320('profile',profile);
 g:=community_portal_v320('create','{"name":"Club A","listed":true}')->>'selected';
 perform set_config('request.headers',jsonb_build_object('x-community-id',g)::text,true);
 assert is_kadro_admin();
 perform add_football_player_v301('Ada','striker',3.5);
 select id into strict member_id from players where name='Ada';
 insert into matches(id,team_size_label,formation_id,formation_name) values(g,'6v6','f','f');
 insert into team_fund_entries(currency,kind,amount_cents,payer) values ('TRY','contribution',200,'Test');
 assert (select collected_cents=200 from team_fund_pools where currency='TRY');
 select code into player_code from create_player_invite_v213(member_id);
 invite:=community_portal_v320('invite',jsonb_build_object('group_id',g))->>'code';
 perform set_config('request.jwt.claim.sub',b,true);
 perform community_portal_v320('profile',profile);
 perform community_portal_v320('request',jsonb_build_object('group_id',g));
 perform community_portal_v320('request',jsonb_build_object('group_id',g));
 assert not exists(select from players);
 assert not exists(select from matches);
 assert not exists(select from team_fund_pools);
 assert not is_kadro_admin();
 begin
  perform community_portal_v320('approve',jsonb_build_object('group_id',g,'user_id',b));
  raise exception 'Self approval allowed' using errcode='XX000';
 exception when raise_exception then null;end;
 perform set_config('request.jwt.claim.sub',a,true);
 assert jsonb_array_length(community_portal_v320('home')->'requests')=1;
 perform community_portal_v320('reject',jsonb_build_object('group_id',g,'user_id',b));
 perform set_config('request.jwt.claim.sub',b,true);
 assert not exists(select from matches);
 perform community_portal_v320('request',jsonb_build_object('group_id',g));
 perform set_config('request.jwt.claim.sub',a,true);
 perform community_portal_v320('approve',jsonb_build_object('group_id',g,'user_id',b));
 perform set_config('request.jwt.claim.sub',b,true);
 assert not is_kadro_staff();
 assert (select count(*)=1 from matches);
 begin
  insert into matches(id,team_size_label,formation_id,formation_name) values('unauthorized','6v6','f','f');
  raise exception 'Member created a match' using errcode='XX000';
 exception when insufficient_privilege then null; end;
 assert redeem_player_invite_v2201(player_code)='ok';
 assert current_player_id()=member_id;
 h:=community_portal_v320('create','{"name":"Club B"}')->>'selected';
 perform set_config('request.headers',jsonb_build_object('x-community-id',h)::text,true);
 assert is_kadro_admin();
 assert current_player_id() is null;
 assert not exists(select from matches);
 assert not exists(select from players);
 assert (select collected_cents=0 from team_fund_pools where currency='TRY');
 perform add_football_player_v301('Ada','striker',3.5);
 assert (select count(*)=1 from players);
 update matches set score_a=10 where id=g;
 assert not found;
 begin
  perform match_prediction_v311(g,null);
  raise exception 'Prediction wrong group' using errcode='XX000';
 exception when raise_exception then null;end;
 perform set_config('request.jwt.claim.sub',c,true);
 j:=community_portal_v320('profile',profile);
 assert not exists(select from jsonb_array_elements(j->'groups') e where e->>'id'=h);
 assert not exists(select from players);
 assert community_portal_v320('join',jsonb_build_object('code',invite))->>'selected'=g;
 perform set_config('request.headers',jsonb_build_object('x-community-id',g)::text,true);
 assert (select count(*)=1 from players);
 assert (select score_a=0 from matches where id=g);
 perform set_config('request.jwt.claim.sub',b,true);
 assert not is_kadro_staff();
 perform set_config('request.jwt.claim.sub',a,true);
 insert into matches(id,team_size_label,formation_id,formation_name) values(g||'new','6v6','f','f');
 perform set_config('request.jwt.claim.sub',b,true);
 assert exists(select from notifications where match_id=g||'new');
 perform set_config('request.headers',jsonb_build_object('x-community-id',h)::text,true);
 assert not exists(select from notifications);
 insert into team_fund_entries(currency,kind,amount_cents,payer) values('EUR','contribution',800,'B');
 assert (select collected_cents=800 from team_fund_pools where currency='EUR');
 perform set_config('request.headers',jsonb_build_object('x-community-id',g)::text,true);
 assert (select collected_cents=0 from team_fund_pools where currency='EUR');
 perform set_config('request.headers','{}',true);
 assert not exists(select from players);
 assert not exists(select from matches);
end $$;
reset role;
do $$ begin
 assert not exists(select from kadro_private.community_invites_v300 where community_id in(select id from communities where owner_id=current_setting('test.admin')::uuid));
 assert not has_table_privilege('anon','public.players','select');
 assert not has_table_privilege('anon','public.matches','select');
 delete from auth.users where id=current_setting('test.member')::uuid;
 assert not exists(select from players where auth_user_id=current_setting('test.member')::uuid);
 assert exists(select from communities where owner_id=current_setting('test.admin')::uuid);
end $$;
rollback;
select 'v3.2.0 membership checks passed';
