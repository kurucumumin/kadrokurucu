SELECT tablename,rowsecurity FROM pg_tables WHERE schemaname='public' AND tablename IN ('court_mvp_votes','communities','community_members','leagues','league_fixtures') ORDER BY tablename;
SELECT has_table_privilege('anon','public.communities','SELECT') AS anon_community_read,
 has_table_privilege('authenticated','public.communities','TRUNCATE') AS auth_community_truncate,
 has_column_privilege('authenticated','public.communities','owner_id','UPDATE') AS auth_owner_update,
 has_function_privilege('anon','public.community_join_v300(uuid)','EXECUTE') AS anon_join,
 has_function_privilege('authenticated','public.community_join_v300(uuid)','EXECUTE') AS auth_join,
 has_schema_privilege('authenticated','kadro_private','USAGE') AS private_usage;
SELECT has_column_privilege('authenticated','public.player_sports','jersey_number','UPDATE') AS jersey_update,
 has_column_privilege('authenticated','public.court_mvp_votes','player_id','UPDATE') AS vote_update,
 has_column_privilege('authenticated','public.court_mvp_votes','voter_id','UPDATE') AS voter_update;
