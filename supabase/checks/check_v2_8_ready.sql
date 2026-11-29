-- Read-only KadroKurucu v2.8 readiness check
select
  to_regclass('public.players') is not null as players_ok,
  to_regclass('public.matches') is not null as matches_ok,
  to_regclass('public.match_players') is not null as match_players_ok,
  to_regclass('public.match_events') is not null as match_events_ok,
  to_regclass('public.app_users') is not null as app_users_ok,
  to_regclass('public.match_attendance') is not null as attendance_ok;

select
  exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='players' and column_name='auth_user_id'
  ) as players_auth_user_id_ok,
  exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='matches' and column_name='venue'
  ) as matches_venue_ok,
  exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='match_events' and column_name='event_type'
  ) as match_event_type_ok,
  exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='match_events' and column_name='assist_player_snapshot_id'
  ) as assist_ok;

select proname
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname='public'
  and proname in (
    'claim_player_profile',
    'current_player_id',
    'is_kadro_staff',
    'is_kadro_admin',
    'update_match_result_v28'
  )
order by proname;
