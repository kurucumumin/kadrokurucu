BEGIN;

CREATE OR REPLACE FUNCTION public.court_replace_player_v3011(
  p_id uuid,
  p_revision bigint,
  p_team text,
  p_old_player bigint,
  p_new_player bigint
)
RETURNS public.court_matches
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path=''
AS $$
DECLARE
  m public.court_matches%rowtype;
  source_roster jsonb;
  new_roster jsonb;
  new_player jsonb;
  setter_count integer;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_kadro_staff() THEN
    RAISE EXCEPTION 'Organizer required';
  END IF;

  SELECT * INTO STRICT m FROM public.court_matches WHERE id = p_id FOR UPDATE;

  IF p_revision IS DISTINCT FROM m.revision THEN
    RAISE EXCEPTION 'COURT_CONFLICT';
  END IF;

  IF m.status <> 'planned' THEN
    RAISE EXCEPTION 'Only planned matches can be edited';
  END IF;

  IF p_team NOT IN ('A','B') THEN
    RAISE EXCEPTION 'Invalid team';
  END IF;

  IF p_old_player IS NULL OR p_new_player IS NULL OR p_old_player = p_new_player THEN
    RAISE EXCEPTION 'Valid source and replacement players are required';
  END IF;

  source_roster := CASE WHEN p_team = 'A' THEN m.roster_a ELSE m.roster_b END;

  IF NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(source_roster) e WHERE (e->>'id')::bigint = p_old_player
  ) THEN
    RAISE EXCEPTION 'Selected player is not in the team';
  END IF;

  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(m.roster_a || m.roster_b) e WHERE (e->>'id')::bigint = p_new_player
  ) THEN
    RAISE EXCEPTION 'Replacement player is already in the match';
  END IF;

  SELECT jsonb_build_object('id', p.id, 'name', p.name, 'position', s.position_code, 'rating', s.rating)
    INTO new_player
  FROM public.players p
  JOIN public.player_sports s
    ON s.player_id = p.id
   AND s.sport_code = m.sport_code
  WHERE p.id = p_new_player;

  IF new_player IS NULL THEN
    RAISE EXCEPTION 'Replacement player must have a sport profile';
  END IF;

  SELECT jsonb_agg(CASE WHEN (e.elem->>'id')::bigint = p_old_player THEN new_player ELSE e.elem END ORDER BY e.ord)
    INTO new_roster
  FROM jsonb_array_elements(source_roster) WITH ORDINALITY e(elem, ord);

  IF m.sport_code = 'volleyball' THEN
    SELECT count(*) INTO setter_count
    FROM jsonb_array_elements(new_roster) e
    WHERE e->>'position' = 'setter';

    IF setter_count < 1 THEN
      RAISE EXCEPTION 'Each volleyball team must keep at least one setter';
    END IF;
  END IF;

  UPDATE public.court_matches
     SET roster_a = CASE WHEN p_team = 'A' THEN new_roster ELSE m.roster_a END,
         roster_b = CASE WHEN p_team = 'B' THEN new_roster ELSE m.roster_b END,
         revision = m.revision + 1
   WHERE id = p_id
   RETURNING * INTO m;

  RETURN m;
END;
$$;

REVOKE ALL ON FUNCTION public.court_replace_player_v3011(uuid,bigint,text,bigint,bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.court_replace_player_v3011(uuid,bigint,text,bigint,bigint) TO authenticated;

COMMIT;
