-- Basketball and volleyball only. Requires apply_v2211_multisport.sql.
BEGIN;
-- Staff can create sport profiles and rate players; normal players cannot edit ratings.
GRANT UPDATE (rating) ON public.player_sports TO authenticated;
DROP POLICY IF EXISTS v2220_staff_profile_insert ON public.player_sports;
CREATE POLICY v2220_staff_profile_insert ON public.player_sports FOR INSERT TO authenticated WITH CHECK ((SELECT public.is_kadro_staff()) AND rating IS NULL);
DROP POLICY IF EXISTS v2220_staff_profile_update ON public.player_sports;
CREATE POLICY v2220_staff_profile_update ON public.player_sports FOR UPDATE TO authenticated USING ((SELECT public.is_kadro_staff())) WITH CHECK ((SELECT public.is_kadro_staff()));
CREATE OR REPLACE FUNCTION kadro_private.guard_sport_rating_v2220() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
BEGIN
  IF current_user IN ('authenticated','anon') AND NEW.rating IS DISTINCT FROM OLD.rating AND NOT public.is_kadro_staff() THEN
    RAISE EXCEPTION 'Organizer or admin role required for rating';
  END IF;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION kadro_private.guard_sport_rating_v2220() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS v2220_guard_sport_rating ON public.player_sports;
CREATE TRIGGER v2220_guard_sport_rating BEFORE UPDATE ON public.player_sports FOR EACH ROW EXECUTE FUNCTION kadro_private.guard_sport_rating_v2220();

CREATE TABLE IF NOT EXISTS public.court_matches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sport_code text NOT NULL CHECK(sport_code IN ('basketball','volleyball')),
  players_per_team integer NOT NULL,
  title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 100),
  created_at timestamptz NOT NULL DEFAULT now(),
  roster_a jsonb NOT NULL CHECK(jsonb_typeof(roster_a)='array'),
  roster_b jsonb NOT NULL CHECK(jsonb_typeof(roster_b)='array'),
  status text NOT NULL DEFAULT 'planned' CHECK(status IN ('planned','live','completed')),
  revision bigint NOT NULL DEFAULT 0 CHECK(revision>=0),
  period integer NOT NULL DEFAULT 1 CHECK(period BETWEEN 1 AND 100),
  best_of integer NOT NULL DEFAULT 5 CHECK(best_of IN (3,5)),
  score_a integer NOT NULL DEFAULT 0 CHECK(score_a>=0),
  score_b integer NOT NULL DEFAULT 0 CHECK(score_b>=0),
  sets_a integer NOT NULL DEFAULT 0 CHECK(sets_a BETWEEN 0 AND 3),
  sets_b integer NOT NULL DEFAULT 0 CHECK(sets_b BETWEEN 0 AND 3),
  period_a integer NOT NULL DEFAULT 0 CHECK(period_a>=0),
  period_b integer NOT NULL DEFAULT 0 CHECK(period_b>=0),
  periods jsonb NOT NULL DEFAULT '[]'::jsonb CHECK(jsonb_typeof(periods)='array'),
  events jsonb NOT NULL DEFAULT '[]'::jsonb CHECK(jsonb_typeof(events)='array'),
  FOREIGN KEY(sport_code,players_per_team) REFERENCES public.sport_formats(sport_code,players_per_team),
  CHECK(jsonb_array_length(roster_a)=players_per_team AND jsonb_array_length(roster_b)=players_per_team)
);
CREATE INDEX IF NOT EXISTS court_matches_sport_created_idx ON public.court_matches(sport_code,created_at DESC,id DESC);
ALTER TABLE public.court_matches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.court_matches FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.court_matches TO authenticated;
GRANT INSERT (sport_code,players_per_team,title,roster_a,roster_b,best_of) ON public.court_matches TO authenticated;
GRANT UPDATE (status,revision,period,score_a,score_b,sets_a,sets_b,period_a,period_b,periods,events) ON public.court_matches TO authenticated;
DROP POLICY IF EXISTS v2220_court_read ON public.court_matches;
CREATE POLICY v2220_court_read ON public.court_matches FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS v2220_court_insert ON public.court_matches;
CREATE POLICY v2220_court_insert ON public.court_matches FOR INSERT TO authenticated WITH CHECK ((SELECT public.is_kadro_staff()));
DROP POLICY IF EXISTS v2220_court_update ON public.court_matches;
CREATE POLICY v2220_court_update ON public.court_matches FOR UPDATE TO authenticated USING ((SELECT public.is_kadro_staff())) WITH CHECK ((SELECT public.is_kadro_staff()));

CREATE OR REPLACE FUNCTION public.create_court_match_v2220(p_sport text,p_title text,p_size integer,p_a bigint[],p_b bigint[],p_best_of integer DEFAULT 5)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE ra jsonb; rb jsonb; mid uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.is_kadro_staff() THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_sport IS NULL OR p_sport NOT IN ('basketball','volleyball') OR p_size IS NULL OR NOT EXISTS(SELECT 1 FROM public.sport_formats WHERE sport_code=p_sport AND players_per_team=p_size) THEN RAISE EXCEPTION 'Invalid sport format'; END IF;
 IF p_a IS NULL OR p_b IS NULL OR cardinality(p_a)<>p_size OR cardinality(p_b)<>p_size OR (SELECT count(DISTINCT x) FROM unnest(p_a||p_b) AS u(x))<>p_size*2 THEN RAISE EXCEPTION 'Unique full teams required'; END IF;
 SELECT jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'position',s.position_code,'rating',s.rating) ORDER BY u.ord) INTO ra FROM unnest(p_a) WITH ORDINALITY u(id,ord) JOIN public.players p ON p.id=u.id JOIN public.player_sports s ON s.player_id=p.id AND s.sport_code=p_sport;
 SELECT jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'position',s.position_code,'rating',s.rating) ORDER BY u.ord) INTO rb FROM unnest(p_b) WITH ORDINALITY u(id,ord) JOIN public.players p ON p.id=u.id JOIN public.player_sports s ON s.player_id=p.id AND s.sport_code=p_sport;
 IF coalesce(jsonb_array_length(ra),0)<>p_size OR coalesce(jsonb_array_length(rb),0)<>p_size THEN RAISE EXCEPTION 'Sport profile required for every player'; END IF;
 INSERT INTO public.court_matches(sport_code,players_per_team,title,roster_a,roster_b,best_of) VALUES(p_sport,p_size,btrim(p_title),ra,rb,p_best_of) RETURNING id INTO mid;
 RETURN mid;
END; $$;
REVOKE ALL ON FUNCTION public.create_court_match_v2220(text,text,integer,bigint[],bigint[],integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.create_court_match_v2220(text,text,integer,bigint[],bigint[],integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.court_action_v2220(p_id uuid,p_revision bigint,p_action text,p_team text DEFAULT NULL,p_player bigint DEFAULT NULL,p_kind text DEFAULT NULL,p_points integer DEFAULT NULL)
RETURNS public.court_matches LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE m public.court_matches%rowtype; target integer; player_name text; pts integer; roster jsonb; needed integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.is_kadro_staff() THEN RAISE EXCEPTION 'Organizer required'; END IF;
 SELECT * INTO STRICT m FROM public.court_matches WHERE id=p_id FOR UPDATE;
 IF p_revision IS DISTINCT FROM m.revision THEN RAISE EXCEPTION 'COURT_CONFLICT'; END IF;
 IF p_action='start' AND m.status='planned' THEN m.status:='live';
 ELSIF m.status='live' THEN
   IF p_action='event' THEN
     IF p_team IS NULL OR p_team NOT IN ('A','B') THEN RAISE EXCEPTION 'Invalid team'; END IF;
     roster:=CASE WHEN p_team='A' THEN m.roster_a ELSE m.roster_b END;
     IF p_player IS NOT NULL THEN
       SELECT x->>'name' INTO player_name FROM jsonb_array_elements(roster) x WHERE (x->>'id')::bigint=p_player;
       IF player_name IS NULL THEN RAISE EXCEPTION 'Player not in team'; END IF;
     END IF;
     IF m.sport_code='basketball' THEN
       IF p_kind='score' AND p_points IN (1,2,3) THEN pts:=p_points;
       ELSIF p_kind IN ('assist','rebound','block','steal','foul','turnover') AND p_player IS NOT NULL AND p_points=0 THEN pts:=0;
       ELSE RAISE EXCEPTION 'Invalid basketball event'; END IF;
     ELSE
       IF p_kind IN ('point','ace','spike','block') AND p_points=1 AND (p_kind='point' OR p_player IS NOT NULL) THEN pts:=1;
       ELSE RAISE EXCEPTION 'Invalid volleyball event'; END IF;
     END IF;
     m.events:=m.events||jsonb_build_array(jsonb_build_object('period',m.period,'team',p_team,'player_id',p_player,'player_name',player_name,'kind',p_kind,'points',pts,'at',clock_timestamp()));
     IF p_team='A' THEN m.period_a:=m.period_a+pts; m.score_a:=m.score_a+pts; ELSE m.period_b:=m.period_b+pts; m.score_b:=m.score_b+pts; END IF;
     IF m.sport_code='volleyball' THEN
       needed:=(m.best_of+1)/2;
       target:=CASE WHEN m.period=m.best_of THEN 15 ELSE 25 END;
       IF greatest(m.period_a,m.period_b)>=target AND abs(m.period_a-m.period_b)>=2 THEN
         m.periods:=m.periods||jsonb_build_array(jsonb_build_object('period',m.period,'a',m.period_a,'b',m.period_b));
         IF m.period_a>m.period_b THEN m.sets_a:=m.sets_a+1; ELSE m.sets_b:=m.sets_b+1; END IF;
         IF greatest(m.sets_a,m.sets_b)>=needed THEN m.status:='completed';
         ELSE m.period:=m.period+1; m.period_a:=0; m.period_b:=0; END IF;
       END IF;
     END IF;
   ELSIF m.sport_code='basketball' AND p_action IN ('next','finish') THEN
     IF p_action='finish' AND (m.period<4 OR m.score_a=m.score_b) THEN RAISE EXCEPTION 'Finish requires four periods and a winner'; END IF;
     IF p_action='next' AND m.period>=4 AND m.score_a<>m.score_b THEN RAISE EXCEPTION 'Finish the match instead'; END IF;
     m.periods:=m.periods||jsonb_build_array(jsonb_build_object('period',m.period,'a',m.period_a,'b',m.period_b));
     IF p_action='finish' THEN m.status:='completed'; ELSE m.period:=m.period+1; m.period_a:=0; m.period_b:=0; END IF;
   ELSE RAISE EXCEPTION 'Invalid action'; END IF;
 ELSE RAISE EXCEPTION 'Match is not available for this action'; END IF;
 UPDATE public.court_matches SET status=m.status,revision=m.revision+1,period=m.period,score_a=m.score_a,score_b=m.score_b,sets_a=m.sets_a,sets_b=m.sets_b,period_a=m.period_a,period_b=m.period_b,periods=m.periods,events=m.events WHERE id=p_id RETURNING * INTO m;
 RETURN m;
END; $$;
REVOKE ALL ON FUNCTION public.court_action_v2220(uuid,bigint,text,text,bigint,text,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.court_action_v2220(uuid,bigint,text,text,bigint,text,integer) TO authenticated;
COMMIT;
