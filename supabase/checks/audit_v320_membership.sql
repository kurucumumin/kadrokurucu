-- Run only immediately after the upgrade, before accepting new signups.
begin read only;
with legacy as (
 select c.id from public.communities c where c.name='KadroKurucu' and not c.discoverable
 and exists(select from public.team_fund_pools f where f.community_id=c.id)
)
select l.id,
 (select count(*) from public.app_users a where not exists(
   select from public.community_members cm where cm.community_id=l.id and cm.user_id=a.user_id
   and cm.role=a.role and cm.player_id is not distinct from a.player_id
 )) as missing_or_changed_members,
 (select count(*) from public.players where community_id<>l.id) as players_elsewhere,
 (select count(*) from public.matches where community_id<>l.id) as matches_elsewhere,
 (select count(*) from public.court_matches where community_id<>l.id) as court_matches_elsewhere,
 (select count(*) from public.team_fund_entries where community_id<>l.id) as fund_entries_elsewhere
from legacy l;
select count(*) as communities_without_owner from public.communities where owner_id is null;
select has_table_privilege('anon','public.players','select') as guest_players,
       has_table_privilege('anon','public.matches','select') as guest_matches;
commit;
