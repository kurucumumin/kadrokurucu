-- Requires v301 sport rosters and v2220 court sports. Run once before deploying.
BEGIN;
GRANT UPDATE (roster_a, roster_b) ON public.court_matches TO authenticated;

-- Validate new volleyball lineups, changes to planned lineups, and match start.
-- Historical rows are not modified. Other sports are unaffected.
CREATE OR REPLACE FUNCTION kadro_private.guard_volleyball_setters_v3012()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE check_lineup boolean;
BEGIN
 IF NEW.sport_code <> 'volleyball' THEN RETURN NEW; END IF;
 IF TG_OP = 'INSERT' THEN
   check_lineup := true;
 ELSE
   check_lineup := NEW.roster_a IS DISTINCT FROM OLD.roster_a OR NEW.roster_b IS DISTINCT FROM OLD.roster_b OR (OLD.status='planned' AND NEW.status='live');
 END IF;
 IF check_lineup AND (NOT EXISTS(SELECT 1 FROM jsonb_array_elements(NEW.roster_a) x WHERE x->>'position'='setter') OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(NEW.roster_b) x WHERE x->>'position'='setter')) THEN
   RAISE EXCEPTION 'VOLLEYBALL_SETTER_REQUIRED';
 END IF;
 RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION kadro_private.guard_volleyball_setters_v3012() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS guard_volleyball_setters_v3012 ON public.court_matches;
CREATE TRIGGER guard_volleyball_setters_v3012 BEFORE INSERT OR UPDATE ON public.court_matches FOR EACH ROW EXECUTE FUNCTION kadro_private.guard_volleyball_setters_v3012();

CREATE OR REPLACE FUNCTION public.court_change_roster_v3012(p_id uuid,p_revision bigint,p_team text,p_old_player bigint,p_new_player bigint,p_swap boolean)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE m public.court_matches%rowtype; src jsonb; dst jsonb; old_p jsonb; new_p jsonb; changed_src jsonb; changed_dst jsonb; ra jsonb; rb jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_team IS NULL OR p_team NOT IN ('A','B') OR p_old_player IS NULL OR p_new_player IS NULL OR p_old_player=p_new_player OR p_swap IS NULL THEN RAISE EXCEPTION 'Invalid roster selection'; END IF;
 SELECT * INTO STRICT m FROM public.court_matches WHERE id=p_id FOR UPDATE;
 IF m.revision IS DISTINCT FROM p_revision THEN RAISE EXCEPTION 'COURT_CONFLICT'; END IF;
 IF m.status<>'planned' OR jsonb_array_length(m.events)<>0 OR jsonb_array_length(m.periods)<>0 OR m.score_a<>0 OR m.score_b<>0 OR m.sets_a<>0 OR m.sets_b<>0 OR m.period_a<>0 OR m.period_b<>0 THEN RAISE EXCEPTION 'Only an unplayed match can be changed'; END IF;
 src:=CASE WHEN p_team='A' THEN m.roster_a ELSE m.roster_b END;
 dst:=CASE WHEN p_team='A' THEN m.roster_b ELSE m.roster_a END;
 SELECT x INTO STRICT old_p FROM jsonb_array_elements(src) x WHERE (x->>'id')::bigint=p_old_player;
 IF p_swap THEN
   SELECT x INTO STRICT new_p FROM jsonb_array_elements(dst) x WHERE (x->>'id')::bigint=p_new_player;
 ELSE
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(src||dst) x WHERE (x->>'id')::bigint=p_new_player) THEN RAISE EXCEPTION 'Player already in match'; END IF;
   SELECT jsonb_build_object('id',p.id,'name',p.name,'position',s.position_code,'rating',s.rating) INTO STRICT new_p FROM public.players p JOIN public.player_sports s ON s.player_id=p.id WHERE p.id=p_new_player AND s.sport_code=m.sport_code FOR SHARE OF p,s;
 END IF;
 SELECT jsonb_agg(CASE WHEN (x.value->>'id')::bigint=p_old_player THEN new_p ELSE x.value END ORDER BY x.ord) INTO changed_src FROM jsonb_array_elements(src) WITH ORDINALITY x(value,ord);
 IF p_swap THEN
   SELECT jsonb_agg(CASE WHEN (x.value->>'id')::bigint=p_new_player THEN old_p ELSE x.value END ORDER BY x.ord) INTO changed_dst FROM jsonb_array_elements(dst) WITH ORDINALITY x(value,ord);
 ELSE changed_dst:=dst; END IF;
 ra:=CASE WHEN p_team='A' THEN changed_src ELSE changed_dst END;
 rb:=CASE WHEN p_team='A' THEN changed_dst ELSE changed_src END;
 IF jsonb_array_length(ra)<>m.players_per_team OR jsonb_array_length(rb)<>m.players_per_team OR (SELECT count(DISTINCT (x->>'id')::bigint) FROM jsonb_array_elements(ra||rb) x)<>m.players_per_team*2 THEN RAISE EXCEPTION 'Invalid roster'; END IF;
 UPDATE public.court_matches SET roster_a=ra,roster_b=rb,revision=m.revision+1 WHERE id=p_id;
END; $$;
REVOKE ALL ON FUNCTION public.court_change_roster_v3012(uuid,bigint,text,bigint,bigint,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.court_change_roster_v3012(uuid,bigint,text,bigint,bigint,boolean) TO authenticated;
COMMIT;
