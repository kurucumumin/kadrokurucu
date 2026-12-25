-- Read-only schema readiness checks. Expected: columns exist and routines/grants true.
SELECT table_name,column_name,data_type FROM information_schema.columns
WHERE table_schema='public' AND (table_name,column_name) IN (('players','additional_positions'),('player_skills_v311','finishing'),('player_sports','additional_positions'));
SELECT f, to_regprocedure(f) IS NOT NULL AS installed,
  has_function_privilege('authenticated',to_regprocedure(f),'EXECUTE') AS authenticated_execute,
  has_function_privilege('anon',to_regprocedure(f),'EXECUTE') AS anon_execute
FROM unnest(ARRAY[
 'public.community_portal_v320(text,jsonb)',
 'public.add_football_player_v312(text,text,numeric,text[])',
 'public.save_football_layout_v312(text,jsonb,jsonb,numeric)',
 'public.member_heartbeat_v312()','public.member_counts_v312()',
 'public.rename_court_match_v312(uuid,bigint,text)',
 'public.add_court_player_v312(text,text,text,numeric,bigint,text[])',
 'public.create_court_match_v312(text,text,integer,bigint[],bigint[],integer,jsonb)',
 'public.court_change_roster_v3012(uuid,bigint,text,bigint,bigint,boolean)'
]) f;
SELECT has_table_privilege('authenticated',to_regclass('kadro_presence_private.community_presence_v320'),'SELECT') AS non_admin_direct_read_must_be_false,
       has_table_privilege('authenticated',to_regclass('kadro_presence_private.community_presence_v320'),'INSERT') AS direct_insert_must_be_false;

SELECT to_regprocedure('kadro_private.active_v320()') IS NOT NULL AS community_scope_ready,
       to_regclass('kadro_presence_private.community_presence_v320') IS NOT NULL AS scoped_presence_ready,
       EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='players'
              AND policyname='selected_community_v320' AND permissive='RESTRICTIVE') AS scoped_players_ready;
