BEGIN;
-- Football only. Keep the existing own-vote rule and allow Admin reads.
-- Never broaden INSERT/UPDATE/DELETE privileges or policies.
ALTER TABLE public.match_mvp_votes ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS mvp_votes_select_own_or_staff ON public.match_mvp_votes;
CREATE POLICY mvp_votes_select_own_or_staff ON public.match_mvp_votes
  FOR SELECT TO authenticated
  USING (voter_user_id = (SELECT auth.uid()) OR (SELECT public.is_kadro_admin()));

-- An explicit Admin check prevents a stale client role from returning a partial
-- report. SECURITY INVOKER retains the existing RLS and table permissions.
CREATE OR REPLACE FUNCTION public.football_mvp_admin_report_v3013(p_match_id text)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = '' AS $$
DECLARE result jsonb;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT public.is_kadro_admin() THEN
    RAISE EXCEPTION 'Admin role required' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.matches m WHERE m.id = p_match_id AND m.is_completed) THEN
    RAISE EXCEPTION 'Completed football match required';
  END IF;
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'player_id', v.player_id,
    'voter_name', COALESCE(NULLIF(btrim(p.name), ''), NULLIF(btrim(u.email), ''), 'Bilinmeyen hesap'),
    'is_own', v.voter_user_id = (SELECT auth.uid())
  ) ORDER BY v.player_id, p.name NULLS LAST, u.email NULLS LAST, v.voter_user_id), '[]'::jsonb)
  INTO result
  FROM public.match_mvp_votes v
  LEFT JOIN public.app_users u ON u.user_id = v.voter_user_id
  LEFT JOIN public.players p ON p.id = u.player_id
  WHERE v.match_id = p_match_id;
  RETURN result;
END;
$$;
REVOKE ALL ON FUNCTION public.football_mvp_admin_report_v3013(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.football_mvp_admin_report_v3013(text) TO authenticated;
COMMIT;
