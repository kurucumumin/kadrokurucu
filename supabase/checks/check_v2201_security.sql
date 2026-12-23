-- Read-only: expected old_claim=false, old_redeem=false, new_anon=false, new_auth=true, private_attempts=false.
SELECT has_function_privilege('authenticated','public.claim_player_profile(bigint)','EXECUTE') AS old_claim,
 has_function_privilege('authenticated','public.redeem_player_invite_v213(text)','EXECUTE') AS old_redeem,
 has_function_privilege('anon','public.redeem_player_invite_v2201(text)','EXECUTE') AS new_anon,
 has_function_privilege('authenticated','public.redeem_player_invite_v2201(text)','EXECUTE') AS new_auth,
 has_table_privilege('authenticated','kadro_private.invite_attempts_v2201','SELECT') AS private_attempts;
SELECT policyname, permissive, cmd FROM pg_policies WHERE schemaname='public' AND tablename='match_attendance' AND policyname LIKE 'attendance_open_%_v2201' ORDER BY policyname;
