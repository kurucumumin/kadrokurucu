-- Requires existing v2211 multisport, v2220 court sports and football schema.
-- Run before deploying the updated Flutter app. Safe to re-run.
BEGIN;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS football_enabled boolean NOT NULL DEFAULT true;
-- Existing players remain football members; new court-only players are explicitly false.
GRANT SELECT (football_enabled), INSERT (football_enabled), UPDATE (football_enabled) ON public.players TO authenticated;
GRANT DELETE ON public.player_sports TO authenticated;
DROP POLICY IF EXISTS v301_staff_profile_delete ON public.player_sports;
CREATE POLICY v301_staff_profile_delete ON public.player_sports FOR DELETE TO authenticated USING ((SELECT public.is_kadro_staff()));
GRANT UPDATE (roster_a, roster_b) ON public.court_matches TO authenticated;

CREATE OR REPLACE FUNCTION public.add_football_player_v301(p_name text,p_position text,p_rating numeric)
RETURNS SETOF public.players LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE existing public.players%rowtype;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_name IS NULL OR char_length(btrim(p_name)) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid name'; END IF;
 SELECT * INTO existing FROM public.players WHERE lower(btrim(name))=lower(btrim(p_name)) FOR UPDATE;
 IF FOUND THEN
   IF existing.football_enabled THEN RAISE EXCEPTION 'Football player already exists'; END IF;
   RETURN QUERY UPDATE public.players SET football_enabled=true,position=p_position,rating=p_rating WHERE id=existing.id RETURNING *;
 ELSE
   RETURN QUERY INSERT INTO public.players(name,position,rating,football_enabled) VALUES(btrim(p_name),p_position,p_rating,true) RETURNING *;
 END IF;
END; $$;
REVOKE ALL ON FUNCTION public.add_football_player_v301(text,text,numeric) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.add_football_player_v301(text,text,numeric) TO authenticated;

CREATE OR REPLACE FUNCTION public.add_court_player_v301(p_sport text,p_name text,p_position text,p_rating numeric,p_existing_id bigint DEFAULT NULL)
RETURNS bigint LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE pid bigint;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_sport IS NULL OR p_sport NOT IN ('basketball','volleyball') OR NOT EXISTS(SELECT 1 FROM public.sport_positions WHERE sport_code=p_sport AND code=p_position) THEN RAISE EXCEPTION 'Invalid sport/position'; END IF;
 IF p_existing_id IS NULL THEN
   IF p_name IS NULL OR char_length(btrim(p_name)) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid name'; END IF;
   -- Legacy football columns are placeholders only; excluded from football pool.
   INSERT INTO public.players(name,position,rating,football_enabled) VALUES(btrim(p_name),'midfield',3.5,false) RETURNING id INTO pid;
 ELSE
   SELECT id INTO STRICT pid FROM public.players WHERE id=p_existing_id FOR UPDATE;
 END IF;
 INSERT INTO public.player_sports(player_id,sport_code,position_code) VALUES(pid,p_sport,p_position);
 IF p_rating IS NOT NULL THEN
   UPDATE public.player_sports SET rating=p_rating WHERE player_id=pid AND sport_code=p_sport;
 END IF;
 RETURN pid;
END; $$;
REVOKE ALL ON FUNCTION public.add_court_player_v301(text,text,text,numeric,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.add_court_player_v301(text,text,text,numeric,bigint) TO authenticated;

CREATE OR REPLACE FUNCTION public.replace_football_player_v301(p_match_id text,p_out bigint,p_in bigint,p_expected jsonb,p_balance numeric)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE m public.matches%rowtype; old_member public.match_players%rowtype; incoming public.players%rowtype; actual jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_out IS NULL OR p_in IS NULL OR p_out=p_in OR p_balance IS NULL OR p_balance NOT BETWEEN 0 AND 100 THEN RAISE EXCEPTION 'Invalid replacement'; END IF;
 SELECT * INTO STRICT m FROM public.matches WHERE id=p_match_id FOR UPDATE;
 IF m.is_completed OR m.live_status IS DISTINCT FROM 'not_started' OR m.score_a<>0 OR m.score_b<>0 OR EXISTS(SELECT 1 FROM public.match_events WHERE match_id=p_match_id) OR EXISTS(SELECT 1 FROM public.match_players WHERE match_id=p_match_id AND goals<>0) THEN RAISE EXCEPTION 'Only an unplayed match without events can be changed'; END IF;
 SELECT jsonb_object_agg(team||':'||slot_id,player_snapshot_id) INTO actual FROM public.match_players WHERE match_id=p_match_id;
 IF actual IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'ROSTER_CONFLICT'; END IF;
 SELECT * INTO STRICT old_member FROM public.match_players WHERE match_id=p_match_id AND player_snapshot_id=p_out FOR UPDATE;
 SELECT * INTO STRICT incoming FROM public.players WHERE id=p_in AND football_enabled FOR SHARE;
 IF EXISTS(SELECT 1 FROM public.match_players WHERE match_id=p_match_id AND player_snapshot_id=p_in) THEN RAISE EXCEPTION 'Player already in lineup'; END IF;
 UPDATE public.match_players SET player_id=incoming.id,player_snapshot_id=incoming.id,player_name=incoming.name,player_position=incoming.position,player_rating=incoming.rating WHERE id=old_member.id;
 -- If the old directory record was deleted long ago, do not recreate it.
 INSERT INTO public.match_attendance(match_id,player_id,status,responded_at)
 SELECT p_match_id,id,'not_going',now() FROM public.players WHERE id=p_out
 ON CONFLICT(match_id,player_id) DO UPDATE SET status=excluded.status,responded_at=excluded.responded_at;
 INSERT INTO public.match_attendance(match_id,player_id,status,responded_at) VALUES(p_match_id,p_in,'going',now())
 ON CONFLICT(match_id,player_id) DO UPDATE SET status=excluded.status,responded_at=excluded.responded_at;
 UPDATE public.matches SET balance_percent=p_balance WHERE id=p_match_id;
END; $$;
REVOKE ALL ON FUNCTION public.replace_football_player_v301(text,bigint,bigint,jsonb,numeric) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.replace_football_player_v301(text,bigint,bigint,jsonb,numeric) TO authenticated;

CREATE OR REPLACE FUNCTION public.replace_court_player_v301(p_id uuid,p_revision bigint,p_out bigint,p_in bigint)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE m public.court_matches%rowtype; new_player jsonb; ra jsonb; rb jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_out IS NULL OR p_in IS NULL OR p_out=p_in THEN RAISE EXCEPTION 'Invalid replacement'; END IF;
 SELECT * INTO STRICT m FROM public.court_matches WHERE id=p_id FOR UPDATE;
 IF m.revision IS DISTINCT FROM p_revision THEN RAISE EXCEPTION 'COURT_CONFLICT'; END IF;
 IF m.status<>'planned' OR jsonb_array_length(m.events)<>0 OR m.score_a<>0 OR m.score_b<>0 OR m.sets_a<>0 OR m.sets_b<>0 OR m.period_a<>0 OR m.period_b<>0 OR jsonb_array_length(m.periods)<>0 THEN RAISE EXCEPTION 'Only an unplayed match can be changed'; END IF;
 IF (SELECT count(*) FROM jsonb_array_elements(m.roster_a||m.roster_b) x WHERE (x->>'id')::bigint=p_out)<>1 OR EXISTS(SELECT 1 FROM jsonb_array_elements(m.roster_a||m.roster_b) x WHERE (x->>'id')::bigint=p_in) THEN RAISE EXCEPTION 'Invalid roster players'; END IF;
 SELECT jsonb_build_object('id',p.id,'name',p.name,'position',s.position_code,'rating',s.rating) INTO STRICT new_player FROM public.players p JOIN public.player_sports s ON s.player_id=p.id WHERE p.id=p_in AND s.sport_code=m.sport_code FOR SHARE OF p,s;
 SELECT jsonb_agg(CASE WHEN (x.value->>'id')::bigint=p_out THEN new_player ELSE x.value END ORDER BY x.ord) INTO ra FROM jsonb_array_elements(m.roster_a) WITH ORDINALITY x(value,ord);
 SELECT jsonb_agg(CASE WHEN (x.value->>'id')::bigint=p_out THEN new_player ELSE x.value END ORDER BY x.ord) INTO rb FROM jsonb_array_elements(m.roster_b) WITH ORDINALITY x(value,ord);
 UPDATE public.court_matches SET roster_a=ra,roster_b=rb,revision=m.revision+1 WHERE id=p_id;
END; $$;
REVOKE ALL ON FUNCTION public.replace_court_player_v301(uuid,bigint,bigint,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.replace_court_player_v301(uuid,bigint,bigint,bigint) TO authenticated;
COMMIT;
