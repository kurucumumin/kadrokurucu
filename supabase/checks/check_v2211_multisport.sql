SELECT s.code, s.label,
 (SELECT count(*) FROM public.sport_positions p WHERE p.sport_code=s.code) AS positions,
 (SELECT array_agg(f.players_per_team ORDER BY f.players_per_team) FROM public.sport_formats f WHERE f.sport_code=s.code) AS formats
FROM public.sports s ORDER BY s.code;
SELECT tablename,rowsecurity FROM pg_tables WHERE schemaname='public' AND tablename IN ('sports','sport_positions','sport_formats','player_sports') ORDER BY tablename;
SELECT has_table_privilege('anon','public.player_sports','SELECT') AS anon_profile_read,
 has_column_privilege('authenticated','public.player_sports','position_code','INSERT') AS position_insert,
 has_column_privilege('authenticated','public.player_sports','position_code','UPDATE') AS position_update,
 has_column_privilege('authenticated','public.player_sports','rating','INSERT') AS rating_insert,
 has_column_privilege('authenticated','public.player_sports','rating','UPDATE') AS rating_update,
 has_column_privilege('authenticated','public.player_sports','player_id','UPDATE') AS identity_update,
 has_table_privilege('authenticated','public.player_sports','TRUNCATE') AS profile_truncate;
