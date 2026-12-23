BEGIN;
-- Existing core tables, account roles and match lifecycle remain unchanged.
ALTER TABLE public.matches ADD COLUMN IF NOT EXISTS weather_condition text NOT NULL DEFAULT '' CHECK (weather_condition IN ('','sunny','cloudy','rain','snow','windy','fog'));
ALTER TABLE public.matches ADD COLUMN IF NOT EXISTS temperature_c integer CHECK (temperature_c BETWEEN -50 AND 60);

-- Small normalized PNG avatars are intentionally loaded only on profile screens.
CREATE TABLE IF NOT EXISTS public.player_bio_v311 (
 player_id bigint PRIMARY KEY REFERENCES public.players(id) ON DELETE CASCADE,
 birth_place text NOT NULL DEFAULT '' CHECK (char_length(birth_place)<=100),
 height_cm integer CHECK (height_cm BETWEEN 80 AND 250),
 weight_kg numeric(5,1) CHECK (weight_kg BETWEEN 20 AND 300),
 preferred_foot text NOT NULL DEFAULT '' CHECK (preferred_foot IN ('','right','left','both')),
 avatar_png text CHECK (avatar_png IS NULL OR (char_length(avatar_png)<=400000 AND avatar_png ~ '^iVBORw0KGgo[A-Za-z0-9+/]*={0,2}$'))
);
CREATE TABLE IF NOT EXISTS public.account_avatar_v311 (
 user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 avatar_png text CHECK (avatar_png IS NULL OR (char_length(avatar_png)<=400000 AND avatar_png ~ '^iVBORw0KGgo[A-Za-z0-9+/]*={0,2}$'))
);
CREATE TABLE IF NOT EXISTS public.player_skills_v311 (
 player_id bigint PRIMARY KEY REFERENCES public.players(id) ON DELETE CASCADE,
 market_value bigint CHECK (market_value BETWEEN 0 AND 1000000000),
 pace integer CHECK(pace BETWEEN 0 AND 100),
 passing integer CHECK(passing BETWEEN 0 AND 100),
 shooting integer CHECK(shooting BETWEEN 0 AND 100),
 physical integer CHECK(physical BETWEEN 0 AND 100),
 defending integer CHECK(defending BETWEEN 0 AND 100),
 technique integer CHECK(technique BETWEEN 0 AND 100)
);
ALTER TABLE public.player_bio_v311 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.account_avatar_v311 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_skills_v311 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.player_bio_v311, public.account_avatar_v311, public.player_skills_v311 FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.player_bio_v311, public.account_avatar_v311, public.player_skills_v311 TO authenticated;
DROP POLICY IF EXISTS bio_read ON public.player_bio_v311;
CREATE POLICY bio_read ON public.player_bio_v311 FOR SELECT TO authenticated USING ((SELECT auth.uid()) IS NOT NULL AND EXISTS (SELECT 1 FROM public.players p WHERE p.id=player_id));
DROP POLICY IF EXISTS bio_write ON public.player_bio_v311;
CREATE POLICY bio_write ON public.player_bio_v311 FOR ALL TO authenticated USING ((SELECT auth.uid()) IS NOT NULL AND (player_id=(SELECT public.current_player_id()) OR (SELECT public.is_kadro_admin()))) WITH CHECK ((SELECT auth.uid()) IS NOT NULL AND (player_id=(SELECT public.current_player_id()) OR (SELECT public.is_kadro_admin())));
DROP POLICY IF EXISTS avatar_own ON public.account_avatar_v311;
CREATE POLICY avatar_own ON public.account_avatar_v311 FOR ALL TO authenticated USING (user_id=(SELECT auth.uid())) WITH CHECK (user_id=(SELECT auth.uid()));
DROP POLICY IF EXISTS skills_read ON public.player_skills_v311;
CREATE POLICY skills_read ON public.player_skills_v311 FOR SELECT TO authenticated USING ((SELECT auth.uid()) IS NOT NULL AND EXISTS (SELECT 1 FROM public.players p WHERE p.id=player_id));
DROP POLICY IF EXISTS skills_write ON public.player_skills_v311;
CREATE POLICY skills_write ON public.player_skills_v311 FOR ALL TO authenticated USING ((SELECT auth.uid()) IS NOT NULL AND (SELECT public.is_kadro_admin())) WITH CHECK ((SELECT auth.uid()) IS NOT NULL AND (SELECT public.is_kadro_admin()));

-- No direct vote access: only aggregate counts and one's own choice are returned.
CREATE SCHEMA IF NOT EXISTS kadro_prediction_private;
REVOKE ALL ON SCHEMA kadro_prediction_private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA kadro_prediction_private TO authenticated;
CREATE TABLE IF NOT EXISTS kadro_prediction_private.match_predictions_v311 (
 match_id text NOT NULL REFERENCES public.matches(id) ON DELETE CASCADE,
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 team text NOT NULL CHECK (team IN ('A','B')),
 PRIMARY KEY(match_id,user_id)
);
ALTER TABLE kadro_prediction_private.match_predictions_v311 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON kadro_prediction_private.match_predictions_v311 FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION kadro_prediction_private.prediction_v311(p_match_id text,p_team text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE m public.matches%rowtype; u uuid := auth.uid(); opened boolean; a_count bigint; b_count bigint; mine text;
BEGIN
 IF u IS NULL OR NOT EXISTS(SELECT 1 FROM public.app_users WHERE user_id=u) THEN RAISE EXCEPTION 'Sign in required'; END IF;
 -- Serialize against the existing match start/update path; reads need no write lock.
 IF p_team IS NOT NULL THEN
   SELECT * INTO m FROM public.matches WHERE id=p_match_id FOR UPDATE;
 ELSE
   SELECT * INTO m FROM public.matches WHERE id=p_match_id;
 END IF;
 IF NOT FOUND THEN RAISE EXCEPTION 'Match not found'; END IF;
 opened := NOT m.is_completed AND m.live_status='not_started' AND m.live_started_at IS NULL AND m.live_elapsed_seconds=0 AND m.played_at>clock_timestamp()
  AND EXISTS(SELECT 1 FROM public.match_players WHERE match_id=p_match_id AND team='A')
  AND EXISTS(SELECT 1 FROM public.match_players WHERE match_id=p_match_id AND team='B');
 IF p_team IS NOT NULL THEN
   IF p_team NOT IN ('A','B') OR NOT coalesce(opened,false) THEN RAISE EXCEPTION 'Voting is closed'; END IF;
   INSERT INTO kadro_prediction_private.match_predictions_v311(match_id,user_id,team) VALUES(p_match_id,u,p_team)
   ON CONFLICT(match_id,user_id) DO UPDATE SET team=excluded.team;
 END IF;
 SELECT count(*) FILTER(WHERE team='A'),count(*) FILTER(WHERE team='B'),max(team) FILTER(WHERE user_id=u)
 INTO a_count,b_count,mine FROM kadro_prediction_private.match_predictions_v311 WHERE match_id=p_match_id;
 RETURN jsonb_build_object('a',a_count,'b',b_count,'mine',mine,'open',coalesce(opened,false));
END; $$;
REVOKE ALL ON FUNCTION kadro_prediction_private.prediction_v311(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION kadro_prediction_private.prediction_v311(text,text) TO authenticated;
CREATE OR REPLACE FUNCTION public.match_prediction_v311(p_match_id text,p_team text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT kadro_prediction_private.prediction_v311(p_match_id,p_team); $$;
REVOKE ALL ON FUNCTION public.match_prediction_v311(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.match_prediction_v311(text,text) TO authenticated;
COMMIT;
