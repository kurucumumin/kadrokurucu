SELECT has_function_privilege('authenticated','public.court_change_roster_v3012(uuid,bigint,text,bigint,bigint,boolean)','EXECUTE') AS auth_rpc,
       has_function_privilege('anon','public.court_change_roster_v3012(uuid,bigint,text,bigint,bigint,boolean)','EXECUTE') AS anon_rpc;
SELECT tgname,tgenabled FROM pg_trigger WHERE tgrelid='public.court_matches'::regclass AND tgname='guard_volleyball_setters_v3012';
-- Old planned matches needing repair before start (read only):
SELECT id,title FROM public.court_matches WHERE sport_code='volleyball' AND status='planned'
AND (NOT EXISTS(SELECT 1 FROM jsonb_array_elements(roster_a) x WHERE x->>'position'='setter') OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(roster_b) x WHERE x->>'position'='setter'));
