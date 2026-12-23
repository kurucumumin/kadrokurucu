SELECT relrowsecurity AS court_rls FROM pg_class WHERE oid='public.court_matches'::regclass;
SELECT has_table_privilege('anon','public.court_matches','SELECT') AS anon_read,
       has_table_privilege('authenticated','public.court_matches','SELECT') AS auth_read,
       has_table_privilege('authenticated','public.court_matches','TRUNCATE') AS auth_truncate,
       has_function_privilege('anon','public.court_action_v2220(uuid,bigint,text,text,bigint,text,integer)','EXECUTE') AS anon_action,
       has_function_privilege('authenticated','public.court_action_v2220(uuid,bigint,text,text,bigint,text,integer)','EXECUTE') AS auth_action;
SELECT tgname,tgenabled FROM pg_trigger WHERE tgrelid='public.player_sports'::regclass AND tgname='v2220_guard_sport_rating';
SELECT tablename,policyname,cmd FROM pg_policies WHERE schemaname='public' AND (tablename='court_matches' OR policyname LIKE 'v2220_staff%') ORDER BY tablename,policyname;
SELECT has_column_privilege('authenticated','public.player_sports','rating','INSERT') AS rating_insert,
       has_column_privilege('authenticated','public.player_sports','rating','UPDATE') AS rating_update_with_guard,
       has_column_privilege('authenticated','public.player_sports','player_id','UPDATE') AS identity_update;
