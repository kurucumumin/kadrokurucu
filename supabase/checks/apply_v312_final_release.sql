-- Requires v3.2.0 community_access_v320 plus previous sport/profile migrations.
-- Compatible with the earlier v3.1.2 release: safe to rerun after the community upgrade.
BEGIN;
DO $$ BEGIN
 IF to_regprocedure('kadro_private.active_v320()') IS NULL
 OR to_regprocedure('public.community_portal_v320(text,jsonb)') IS NULL THEN
   RAISE EXCEPTION 'Apply community_access_v320 first (after backup and tested migration)';
 END IF;
END $$;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS additional_positions text[] NOT NULL DEFAULT '{}'::text[];
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.players'::regclass AND conname='players_additional_positions_v312') THEN
  ALTER TABLE public.players ADD CONSTRAINT players_additional_positions_v312 CHECK (
    cardinality(additional_positions)<=8 AND
    array_position(additional_positions,NULL) IS NULL AND
    additional_positions <@ ARRAY['goalkeeper','leftBack','centerBack','rightBack','leftWing','midfield','rightWing','striker']::text[]
  );
 END IF;
END $$;
REVOKE SELECT(additional_positions) ON public.players FROM anon;
GRANT SELECT(additional_positions) ON public.players TO authenticated;
GRANT UPDATE(additional_positions), INSERT(additional_positions) ON public.players TO authenticated;
ALTER TABLE public.player_skills_v311 ADD COLUMN IF NOT EXISTS finishing integer CHECK (finishing BETWEEN 0 AND 100);

-- Atomic add/reactivate with multi-position settings, using the original
-- football registration routine (including its name and staff checks).
CREATE OR REPLACE FUNCTION public.add_football_player_v312(p_name text,p_position text,p_rating numeric,p_extra text[])
RETURNS SETOF public.players LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE p public.players%rowtype;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 SELECT * INTO STRICT p FROM public.add_football_player_v301(p_name,p_position,p_rating);
 RETURN QUERY UPDATE public.players SET additional_positions=coalesce(p_extra,'{}'::text[]) WHERE id=p.id RETURNING *;
END $$;
REVOKE ALL ON FUNCTION public.add_football_player_v312(text,text,numeric,text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.add_football_player_v312(text,text,numeric,text[]) TO authenticated;

-- Saved lineup permutations retain all slot keys, player snapshots,
-- position distribution, score/events, attendance and prediction votes.
CREATE OR REPLACE FUNCTION public.save_football_layout_v312(p_match_id text,p_expected jsonb,p_next jsonb,p_balance numeric)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE m public.matches%rowtype; actual jsonb; snapshots jsonb; before_counts jsonb; after_counts jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_balance IS NULL OR p_balance NOT BETWEEN 0 AND 100 OR jsonb_typeof(p_next) IS DISTINCT FROM 'object' OR jsonb_typeof(p_expected) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Invalid layout'; END IF;
 SELECT * INTO STRICT m FROM public.matches WHERE id=p_match_id FOR UPDATE;
 IF m.is_completed OR m.live_status IS DISTINCT FROM 'not_started' OR m.live_started_at IS NOT NULL OR m.live_elapsed_seconds<>0 OR m.score_a<>0 OR m.score_b<>0 OR EXISTS(SELECT 1 FROM public.match_events WHERE match_id=p_match_id) OR EXISTS(SELECT 1 FROM public.match_players WHERE match_id=p_match_id AND goals<>0) THEN RAISE EXCEPTION 'Only an unplayed match without events can be changed'; END IF;
 PERFORM 1 FROM public.match_players WHERE match_id=p_match_id FOR UPDATE;
 SELECT jsonb_object_agg(team||':'||slot_id,player_snapshot_id), jsonb_object_agg(player_snapshot_id::text,to_jsonb(mp)) INTO actual,snapshots FROM public.match_players mp WHERE match_id=p_match_id;
 IF actual IS NULL OR actual IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'ROSTER_CONFLICT'; END IF;
 IF (SELECT array_agg(key ORDER BY key) FROM jsonb_each(actual)) IS DISTINCT FROM (SELECT array_agg(key ORDER BY key) FROM jsonb_each(p_next))
 OR (SELECT array_agg(value ORDER BY value) FROM jsonb_each(actual)) IS DISTINCT FROM (SELECT array_agg(value ORDER BY value) FROM jsonb_each(p_next))
 OR (SELECT count(DISTINCT value) FROM jsonb_each(p_next)) <> (SELECT count(*) FROM jsonb_each(p_next))
 THEN RAISE EXCEPTION 'Invalid player permutation'; END IF;
 SELECT jsonb_object_agg(team||':'||player_position,n) INTO before_counts FROM (
   SELECT team,player_position,count(*) n FROM public.match_players WHERE match_id=p_match_id GROUP BY team,player_position
 ) grouped_before;
 SELECT jsonb_object_agg(team||':'||pos,n) INTO after_counts FROM (
   SELECT split_part(j.key,':',1) team, snapshots->(j.value #>> '{}')->>'player_position' pos,count(*) n
   FROM jsonb_each(p_next) j GROUP BY 1,2
 ) grouped_after;
 IF before_counts IS DISTINCT FROM after_counts THEN RAISE EXCEPTION 'Same position required for cross-team swap'; END IF;
 UPDATE public.match_players t SET
   player_id=(snapshots->(j.value #>> '{}')->>'player_id')::bigint,
   player_snapshot_id=(j.value #>> '{}')::bigint,
   player_name=snapshots->(j.value #>> '{}')->>'player_name',
   player_position=snapshots->(j.value #>> '{}')->>'player_position',
   player_rating=(snapshots->(j.value #>> '{}')->>'player_rating')::numeric,
   goals=(snapshots->(j.value #>> '{}')->>'goals')::integer
 FROM jsonb_each(p_next) j WHERE t.match_id=p_match_id AND t.team||':'||t.slot_id=j.key;
 UPDATE public.matches SET balance_percent=p_balance WHERE id=p_match_id;
END $$;
REVOKE ALL ON FUNCTION public.save_football_layout_v312(text,jsonb,jsonb,numeric) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.save_football_layout_v312(text,jsonb,jsonb,numeric) TO authenticated;

-- Community-specific presence. No global account totals or identities exposed.
-- The old v312 global heartbeat table is left untouched; new calls never read it.
CREATE SCHEMA IF NOT EXISTS kadro_presence_private;
REVOKE ALL ON SCHEMA kadro_presence_private FROM PUBLIC,anon,authenticated;
GRANT USAGE ON SCHEMA kadro_presence_private TO authenticated;
CREATE TABLE IF NOT EXISTS kadro_presence_private.community_presence_v320 (
 community_id uuid NOT NULL,
 user_id uuid NOT NULL,
 last_seen timestamptz NOT NULL,
 PRIMARY KEY(community_id,user_id),
 FOREIGN KEY(community_id,user_id) REFERENCES public.community_members(community_id,user_id) ON DELETE CASCADE
);
ALTER TABLE kadro_presence_private.community_presence_v320 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON kadro_presence_private.community_presence_v320 FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION kadro_presence_private.pulse_v312()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE u uuid := auth.uid(); gid uuid := kadro_private.active_v320();
BEGIN
 IF u IS NULL OR gid IS NULL THEN RAISE EXCEPTION 'Community membership required'; END IF;
 INSERT INTO kadro_presence_private.community_presence_v320(community_id,user_id,last_seen)
 VALUES(gid,u,clock_timestamp())
 ON CONFLICT(community_id,user_id) DO UPDATE SET last_seen=excluded.last_seen
 WHERE community_presence_v320.last_seen<clock_timestamp()-interval '20 seconds';
END $$;
CREATE OR REPLACE FUNCTION kadro_presence_private.counts_v312()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE gid uuid := kadro_private.active_v320();
BEGIN
 IF auth.uid() IS NULL OR gid IS NULL OR NOT coalesce(public.is_kadro_admin(),false) THEN
  RAISE EXCEPTION 'Community admin required';
 END IF;
 RETURN jsonb_build_object(
 'total',(SELECT count(*) FROM public.community_members WHERE community_id=gid),
 'online',(SELECT count(*) FROM kadro_presence_private.community_presence_v320
            WHERE community_id=gid AND last_seen>=clock_timestamp()-interval '2 minutes'));
END $$;
REVOKE ALL ON FUNCTION kadro_presence_private.pulse_v312(),kadro_presence_private.counts_v312() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION kadro_presence_private.pulse_v312(),kadro_presence_private.counts_v312() TO authenticated;
CREATE OR REPLACE FUNCTION public.member_heartbeat_v312()
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT kadro_presence_private.pulse_v312(); $$;
CREATE OR REPLACE FUNCTION public.member_counts_v312()
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT kadro_presence_private.counts_v312(); $$;
REVOKE ALL ON FUNCTION public.member_heartbeat_v312(),public.member_counts_v312() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.member_heartbeat_v312(),public.member_counts_v312() TO authenticated;

-- Court match title: revision-aware, preserves sets/events and scores.
GRANT UPDATE(title,revision) ON public.court_matches TO authenticated;
CREATE OR REPLACE FUNCTION public.rename_court_match_v312(p_id uuid,p_revision bigint,p_title text)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_title IS NULL OR char_length(btrim(p_title)) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid title'; END IF;
 UPDATE public.court_matches SET title=btrim(p_title),revision=revision+1 WHERE id=p_id AND revision=p_revision;
 IF NOT FOUND THEN RAISE EXCEPTION 'COURT_CONFLICT'; END IF;
END $$;
REVOKE ALL ON FUNCTION public.rename_court_match_v312(uuid,bigint,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.rename_court_match_v312(uuid,bigint,text) TO authenticated;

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
   IF (old_p->>'position') IS NULL OR (old_p->>'position') IS DISTINCT FROM (new_p->>'position') THEN RAISE EXCEPTION 'Same position required for cross-team swap'; END IF;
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

-- Extra positions are independent per sport; validate against the existing catalog.
ALTER TABLE public.player_sports ADD COLUMN IF NOT EXISTS additional_positions text[] NOT NULL DEFAULT '{}'::text[];
GRANT SELECT(additional_positions),UPDATE(additional_positions) ON public.player_sports TO authenticated;
CREATE OR REPLACE FUNCTION kadro_private.guard_court_positions_v312()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
BEGIN
 IF TG_OP='UPDATE' THEN
   IF NEW.additional_positions IS NOT DISTINCT FROM OLD.additional_positions THEN RETURN NEW; END IF;
 END IF;
 IF cardinality(NEW.additional_positions)>12 OR array_position(NEW.additional_positions,NULL) IS NOT NULL OR
    EXISTS(SELECT 1 FROM unnest(NEW.additional_positions) x(code) WHERE NOT EXISTS(
      SELECT 1 FROM public.sport_positions WHERE sport_code=NEW.sport_code AND code=x.code
    )) THEN RAISE EXCEPTION 'Invalid sport position'; END IF;
 IF current_user IN ('authenticated','anon') AND cardinality(NEW.additional_positions)>0 AND NOT coalesce(public.is_kadro_staff(),false) THEN
   RAISE EXCEPTION 'Organizer required';
 END IF;
 IF TG_OP='UPDATE' AND current_user IN ('authenticated','anon') AND NOT coalesce(public.is_kadro_staff(),false) THEN
   RAISE EXCEPTION 'Organizer required';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION kadro_private.guard_court_positions_v312() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS guard_court_positions_v312 ON public.player_sports;
CREATE TRIGGER guard_court_positions_v312 BEFORE INSERT OR UPDATE ON public.player_sports FOR EACH ROW EXECUTE FUNCTION kadro_private.guard_court_positions_v312();

CREATE OR REPLACE FUNCTION public.add_court_player_v312(p_sport text,p_name text,p_position text,p_rating numeric,p_existing_id bigint,p_extra text[])
RETURNS bigint LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE pid bigint;
BEGIN
 pid:=public.add_court_player_v301(p_sport,p_name,p_position,p_rating,p_existing_id);
 UPDATE public.player_sports SET additional_positions=coalesce(p_extra,'{}'::text[]) WHERE player_id=pid AND sport_code=p_sport;
 RETURN pid;
END $$;
REVOKE ALL ON FUNCTION public.add_court_player_v312(text,text,text,numeric,bigint,text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.add_court_player_v312(text,text,text,numeric,bigint,text[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_court_match_v312(p_sport text,p_title text,p_size integer,p_a bigint[],p_b bigint[],p_best_of integer,p_positions jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE ra jsonb; rb jsonb; mid uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.is_kadro_staff() THEN RAISE EXCEPTION 'Organizer required'; END IF;
 IF p_sport IS NULL OR p_sport NOT IN ('basketball','volleyball') OR p_size IS NULL OR NOT EXISTS(SELECT 1 FROM public.sport_formats WHERE sport_code=p_sport AND players_per_team=p_size) THEN RAISE EXCEPTION 'Invalid sport format'; END IF;
 IF jsonb_typeof(p_positions) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Invalid match positions'; END IF;
 IF p_a IS NULL OR p_b IS NULL OR cardinality(p_a)<>p_size OR cardinality(p_b)<>p_size OR (SELECT count(DISTINCT x) FROM unnest(p_a||p_b) AS u(x))<>p_size*2 THEN RAISE EXCEPTION 'Unique full teams required'; END IF;
 SELECT jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'position',coalesce(p_positions->>u.id::text,s.position_code),'rating',s.rating) ORDER BY u.ord) INTO ra FROM unnest(p_a) WITH ORDINALITY u(id,ord) JOIN public.players p ON p.id=u.id JOIN public.player_sports s ON s.player_id=p.id AND s.sport_code=p_sport AND (coalesce(p_positions->>u.id::text,s.position_code)=s.position_code OR coalesce(p_positions->>u.id::text,s.position_code)=ANY(s.additional_positions));
 SELECT jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'position',coalesce(p_positions->>u.id::text,s.position_code),'rating',s.rating) ORDER BY u.ord) INTO rb FROM unnest(p_b) WITH ORDINALITY u(id,ord) JOIN public.players p ON p.id=u.id JOIN public.player_sports s ON s.player_id=p.id AND s.sport_code=p_sport AND (coalesce(p_positions->>u.id::text,s.position_code)=s.position_code OR coalesce(p_positions->>u.id::text,s.position_code)=ANY(s.additional_positions));
 IF coalesce(jsonb_array_length(ra),0)<>p_size OR coalesce(jsonb_array_length(rb),0)<>p_size THEN RAISE EXCEPTION 'Sport profile required for every player'; END IF;
 INSERT INTO public.court_matches(sport_code,players_per_team,title,roster_a,roster_b,best_of) VALUES(p_sport,p_size,btrim(p_title),ra,rb,p_best_of) RETURNING id INTO mid;
 RETURN mid;
END; $$;
REVOKE ALL ON FUNCTION public.create_court_match_v312(text,text,integer,bigint[],bigint[],integer,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.create_court_match_v312(text,text,integer,bigint[],bigint[],integer,jsonb) TO authenticated;

COMMIT;
