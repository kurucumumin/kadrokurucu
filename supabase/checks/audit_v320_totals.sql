-- Read-only comparison on 3.1.1 and 3.2.0. Pause writes while comparing.
-- Save both results. The number of funds increases by two for each pre-existing community.
begin read only;
select
 (select count(*) from public.app_users) as accounts,
 (select count(*) from public.app_users where role='admin') as legacy_admins,
 (select count(*) from public.app_users where player_id is not null) as linked_accounts,
 (select count(*) from public.players) as players,
 (select count(*) from public.matches) as football_matches,
 (select count(*) from public.match_players) as roster_rows,
 (select count(*) from public.match_events) as match_events,
 (select count(*) from public.match_attendance) as attendance,
 (select count(*) from public.match_mvp_votes) as votes,
 (select count(*) from public.court_matches) as court_matches,
 (select count(*) from public.league_fixtures) as fixtures,
 (select count(*) from public.team_fund_items) as fund_items,
 (select count(*) from public.team_fund_entries) as ledger_rows;
select currency,sum(collected_cents) as collected,sum(spent_cents) as spent
from public.team_fund_pools group by currency order by currency;
select count(*) as inconsistent_player_links from public.app_users a
full join public.players p on p.id=a.player_id
where (a.player_id is not null or p.auth_user_id is not null)
and a.user_id is distinct from p.auth_user_id;
commit;
