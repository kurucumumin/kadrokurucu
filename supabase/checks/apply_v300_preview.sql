-- Requires v2.23.0. Additive preview: no migration of legacy matches.
BEGIN;
ALTER TABLE public.player_sports ADD COLUMN IF NOT EXISTS jersey_number integer CHECK(jersey_number BETWEEN 0 AND 99);
GRANT UPDATE(jersey_number) ON public.player_sports TO authenticated;
ALTER TABLE public.court_matches ADD COLUMN IF NOT EXISTS completed_at timestamptz;
CREATE OR REPLACE FUNCTION kadro_private.court_completed_v300() RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 IF NEW.status='completed' AND OLD.status<>'completed' THEN NEW.completed_at:=clock_timestamp(); END IF;
 RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION kadro_private.court_completed_v300() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS court_completed_v300 ON public.court_matches;
CREATE TRIGGER court_completed_v300 BEFORE UPDATE ON public.court_matches FOR EACH ROW EXECUTE FUNCTION kadro_private.court_completed_v300();
-- Existing completed matches intentionally have no new voting window.
CREATE TABLE IF NOT EXISTS public.court_mvp_votes (
 match_id uuid NOT NULL REFERENCES public.court_matches(id) ON DELETE CASCADE,
 voter_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE DEFAULT auth.uid(),
 player_id bigint NOT NULL,
 PRIMARY KEY(match_id,voter_id)
);
ALTER TABLE public.court_mvp_votes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.court_mvp_votes FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.court_mvp_votes TO authenticated;
GRANT INSERT(match_id,player_id) ON public.court_mvp_votes TO authenticated;
GRANT UPDATE(player_id) ON public.court_mvp_votes TO authenticated;
DROP POLICY IF EXISTS court_vote_read ON public.court_mvp_votes;
CREATE POLICY court_vote_read ON public.court_mvp_votes FOR SELECT TO authenticated USING(voter_id=auth.uid());
CREATE OR REPLACE FUNCTION kadro_private.court_vote_guard_v300() RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
DECLARE m public.court_matches%rowtype;
BEGIN
 IF auth.uid() IS NULL OR NEW.voter_id IS DISTINCT FROM auth.uid() THEN RAISE EXCEPTION 'Vote ownership required'; END IF;
 IF TG_OP='UPDATE' AND (NEW.match_id IS DISTINCT FROM OLD.match_id OR NEW.voter_id IS DISTINCT FROM OLD.voter_id) THEN RAISE EXCEPTION 'Vote identity cannot change'; END IF;
 SELECT * INTO STRICT m FROM public.court_matches WHERE id=NEW.match_id;
 IF m.status<>'completed' OR m.completed_at IS NULL OR clock_timestamp()>=m.completed_at+interval '24 hours' THEN RAISE EXCEPTION 'Voting closed'; END IF;
 IF NEW.player_id IS NOT DISTINCT FROM public.current_player_id() OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(m.roster_a||m.roster_b) p WHERE (p->>'id')::bigint=NEW.player_id) THEN RAISE EXCEPTION 'Invalid candidate'; END IF;
 RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION kadro_private.court_vote_guard_v300() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS court_vote_guard_v300 ON public.court_mvp_votes;
CREATE TRIGGER court_vote_guard_v300 BEFORE INSERT OR UPDATE ON public.court_mvp_votes FOR EACH ROW EXECUTE FUNCTION kadro_private.court_vote_guard_v300();
DROP POLICY IF EXISTS court_vote_insert ON public.court_mvp_votes;
CREATE POLICY court_vote_insert ON public.court_mvp_votes FOR INSERT TO authenticated WITH CHECK(voter_id=auth.uid());
DROP POLICY IF EXISTS court_vote_update ON public.court_mvp_votes;
CREATE POLICY court_vote_update ON public.court_mvp_votes FOR UPDATE TO authenticated USING(voter_id=auth.uid()) WITH CHECK(voter_id=auth.uid());
CREATE OR REPLACE FUNCTION public.court_mvp_result_v300(p_match uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE m public.court_matches%rowtype; winner bigint; total bigint;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
 SELECT * INTO STRICT m FROM public.court_matches WHERE id=p_match;
 IF m.completed_at IS NULL OR m.status<>'completed' THEN RETURN jsonb_build_object('state','unavailable'); END IF;
 IF clock_timestamp()<m.completed_at+interval '24 hours' THEN RETURN jsonb_build_object('state','open','deadline',m.completed_at+interval '24 hours'); END IF;
 WITH counts AS (SELECT player_id,count(*) n FROM public.court_mvp_votes WHERE match_id=p_match GROUP BY player_id), leaders AS (SELECT player_id FROM counts WHERE n=(SELECT max(n) FROM counts)) SELECT CASE WHEN count(*)=1 THEN min(player_id) END INTO winner FROM leaders;
 SELECT count(*) INTO total FROM public.court_mvp_votes WHERE match_id=p_match;
 RETURN jsonb_build_object('state','closed','winner',winner,'votes',total);
END; $$;
REVOKE ALL ON FUNCTION public.court_mvp_result_v300(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.court_mvp_result_v300(uuid) TO authenticated;
-- Independent private community workspace; legacy/global game data is not linked.
CREATE TABLE IF NOT EXISTS public.communities (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), owner_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
 name text NOT NULL CHECK(char_length(btrim(name)) BETWEEN 1 AND 80), created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.community_members (
 community_id uuid NOT NULL REFERENCES public.communities(id) ON DELETE CASCADE,
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 PRIMARY KEY(community_id,user_id)
);
CREATE INDEX IF NOT EXISTS community_members_user_idx ON public.community_members(user_id,community_id);
CREATE TABLE IF NOT EXISTS kadro_private.community_invites_v300 (
 code uuid PRIMARY KEY DEFAULT gen_random_uuid(), community_id uuid NOT NULL REFERENCES public.communities(id) ON DELETE CASCADE,
 expires_at timestamptz NOT NULL DEFAULT now()+interval '7 days'
);
ALTER TABLE kadro_private.community_invites_v300 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON kadro_private.community_invites_v300 FROM PUBLIC,anon,authenticated;
CREATE TABLE IF NOT EXISTS public.leagues (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), community_id uuid NOT NULL REFERENCES public.communities(id) ON DELETE CASCADE,
 name text NOT NULL CHECK(char_length(btrim(name)) BETWEEN 1 AND 80), sport_code text NOT NULL REFERENCES public.sports(code),
 kind text NOT NULL CHECK(kind IN ('league','tournament'))
);
CREATE TABLE IF NOT EXISTS public.league_fixtures (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), league_id uuid NOT NULL REFERENCES public.leagues(id) ON DELETE CASCADE,
 team_a text NOT NULL CHECK(char_length(btrim(team_a)) BETWEEN 1 AND 80), team_b text NOT NULL CHECK(char_length(btrim(team_b)) BETWEEN 1 AND 80),
 played_at timestamptz NOT NULL DEFAULT now(), score_a integer CHECK(score_a BETWEEN 0 AND 999), score_b integer CHECK(score_b BETWEEN 0 AND 999),
 CHECK(lower(btrim(team_a))<>lower(btrim(team_b))), CHECK((score_a IS NULL)=(score_b IS NULL))
);
CREATE INDEX IF NOT EXISTS leagues_community_idx ON public.leagues(community_id);
CREATE INDEX IF NOT EXISTS league_fixtures_league_idx ON public.league_fixtures(league_id,played_at);
ALTER TABLE public.communities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leagues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.league_fixtures ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.communities,public.community_members,public.leagues,public.league_fixtures FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.communities,public.community_members,public.leagues,public.league_fixtures TO authenticated;
GRANT INSERT(name) ON public.communities TO authenticated;
GRANT INSERT(community_id,name,sport_code,kind) ON public.leagues TO authenticated;
GRANT INSERT(league_id,team_a,team_b,played_at) ON public.league_fixtures TO authenticated;
GRANT UPDATE(score_a,score_b) ON public.league_fixtures TO authenticated;
DROP POLICY IF EXISTS community_member_self ON public.community_members;
CREATE POLICY community_member_self ON public.community_members FOR SELECT TO authenticated USING(user_id=auth.uid());
DROP POLICY IF EXISTS community_read ON public.communities;
CREATE POLICY community_read ON public.communities FOR SELECT TO authenticated USING(owner_id=auth.uid() OR EXISTS(SELECT 1 FROM public.community_members cm WHERE cm.community_id=communities.id AND cm.user_id=auth.uid()));
DROP POLICY IF EXISTS community_create ON public.communities;
CREATE POLICY community_create ON public.communities FOR INSERT TO authenticated WITH CHECK(owner_id=auth.uid());
DROP POLICY IF EXISTS league_read ON public.leagues;
CREATE POLICY league_read ON public.leagues FOR SELECT TO authenticated USING(EXISTS(SELECT 1 FROM public.communities c WHERE c.id=leagues.community_id));
DROP POLICY IF EXISTS league_create ON public.leagues;
CREATE POLICY league_create ON public.leagues FOR INSERT TO authenticated WITH CHECK(EXISTS(SELECT 1 FROM public.communities c WHERE c.id=leagues.community_id AND c.owner_id=auth.uid()));
DROP POLICY IF EXISTS fixture_read ON public.league_fixtures;
CREATE POLICY fixture_read ON public.league_fixtures FOR SELECT TO authenticated USING(EXISTS(SELECT 1 FROM public.leagues l WHERE l.id=league_fixtures.league_id));
DROP POLICY IF EXISTS fixture_create ON public.league_fixtures;
CREATE POLICY fixture_create ON public.league_fixtures FOR INSERT TO authenticated WITH CHECK(EXISTS(SELECT 1 FROM public.leagues l JOIN public.communities c ON c.id=l.community_id WHERE l.id=league_fixtures.league_id AND c.owner_id=auth.uid()));
DROP POLICY IF EXISTS fixture_score ON public.league_fixtures;
CREATE POLICY fixture_score ON public.league_fixtures FOR UPDATE TO authenticated USING(EXISTS(SELECT 1 FROM public.leagues l JOIN public.communities c ON c.id=l.community_id WHERE l.id=league_fixtures.league_id AND c.owner_id=auth.uid())) WITH CHECK(EXISTS(SELECT 1 FROM public.leagues l JOIN public.communities c ON c.id=l.community_id WHERE l.id=league_fixtures.league_id AND c.owner_id=auth.uid()));
CREATE OR REPLACE FUNCTION public.community_invite_v300(p_id uuid) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE token uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM public.communities WHERE id=p_id AND owner_id=auth.uid()) THEN RAISE EXCEPTION 'Owner required'; END IF;
 INSERT INTO kadro_private.community_invites_v300(community_id) VALUES(p_id) RETURNING code INTO token;
 RETURN token;
END; $$;
CREATE OR REPLACE FUNCTION public.community_join_v300(p_code uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE cid uuid;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
 DELETE FROM kadro_private.community_invites_v300 WHERE code=p_code AND expires_at>clock_timestamp() RETURNING community_id INTO cid;
 IF cid IS NULL THEN RAISE EXCEPTION 'Invalid or expired invite'; END IF;
 INSERT INTO public.community_members(community_id,user_id) VALUES(cid,auth.uid()) ON CONFLICT DO NOTHING;
END; $$;
REVOKE ALL ON FUNCTION public.community_invite_v300(uuid),public.community_join_v300(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.community_invite_v300(uuid),public.community_join_v300(uuid) TO authenticated;
CREATE OR REPLACE FUNCTION kadro_private.fixture_score_guard_v300() RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
DECLARE sport text;
BEGIN
 IF NEW.score_a IS NULL THEN RETURN NEW; END IF;
 SELECT sport_code INTO STRICT sport FROM public.leagues WHERE id=NEW.league_id;
 IF sport IN ('basketball','volleyball') AND NEW.score_a=NEW.score_b THEN RAISE EXCEPTION 'A winner is required'; END IF;
 IF sport='volleyball' AND NOT ((greatest(NEW.score_a,NEW.score_b)=2 AND least(NEW.score_a,NEW.score_b)<=1) OR (greatest(NEW.score_a,NEW.score_b)=3 AND least(NEW.score_a,NEW.score_b)<=2)) THEN RAISE EXCEPTION 'Enter set score (best of 3 or 5)'; END IF;
 RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION kadro_private.fixture_score_guard_v300() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS fixture_score_guard_v300 ON public.league_fixtures;
CREATE TRIGGER fixture_score_guard_v300 BEFORE UPDATE ON public.league_fixtures FOR EACH ROW EXECUTE FUNCTION kadro_private.fixture_score_guard_v300();
COMMIT;
