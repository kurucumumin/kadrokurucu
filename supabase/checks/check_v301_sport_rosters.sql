-- Read-only post-deployment checks. Expected: column exists, 4 RPCs,
-- all invoker, authenticated execute true, anon execute false, RLS enabled.
SELECT column_name,data_type,column_default,is_nullable FROM information_schema.columns WHERE table_schema='public' AND table_name='players' AND column_name='football_enabled';
SELECT p.proname,p.prosecdef AS security_definer,has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute,has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname IN ('add_football_player_v301','add_court_player_v301','replace_football_player_v301','replace_court_player_v301') ORDER BY p.proname;
SELECT relname,relrowsecurity FROM pg_class WHERE relnamespace='public'::regnamespace AND relname IN ('players','player_sports','matches','match_players','match_attendance','court_matches');
SELECT 'football' AS sport,count(*) FROM public.players WHERE football_enabled UNION ALL SELECT sport_code,count(*) FROM public.player_sports GROUP BY sport_code;
