-- Metadata checks. The RPC itself must also be tried from actual signed-in
-- Admin, Organizer and Player accounts; SQL Editor runs as a privileged role.
SELECT policyname, cmd, roles, qual, with_check
FROM pg_policies WHERE schemaname='public' AND tablename='match_mvp_votes'
ORDER BY cmd, policyname;
SELECT c.relrowsecurity AS rls_enabled
FROM pg_class c WHERE c.oid='public.match_mvp_votes'::regclass;
SELECT has_function_privilege('authenticated','public.football_mvp_admin_report_v3013(text)','EXECUTE') AS authenticated_execute,
       has_function_privilege('anon','public.football_mvp_admin_report_v3013(text)','EXECUTE') AS anon_execute,
       p.prosecdef AS security_definer
FROM pg_proc p WHERE p.oid='public.football_mvp_admin_report_v3013(text)'::regprocedure;
-- Expected: RLS=true, authenticated_execute=true, anon_execute=false,
-- security_definer=false. SELECT policy = own OR admin; write policies unchanged.
