-- v2.20.1 standalone SQL Editor deployment. Apply before publishing new client.
BEGIN;
REVOKE EXECUTE ON FUNCTION public.claim_player_profile(bigint) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.redeem_player_invite_v213(text) FROM PUBLIC, anon, authenticated;
ALTER FUNCTION public.redeem_player_invite_v213(text) SET search_path TO '';
CREATE TABLE IF NOT EXISTS kadro_private.invite_attempts_v2201 (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  window_start timestamptz NOT NULL,
  attempts integer NOT NULL CHECK (attempts >= 0)
);
ALTER TABLE kadro_private.invite_attempts_v2201 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE kadro_private.invite_attempts_v2201 FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION public.create_player_invite_v213(p_player_id bigint)
 RETURNS TABLE(code text, player_id bigint, player_name text, expires_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_name text;
  v_code text;
  v_expires timestamptz := now() + interval '7 days';
begin
  if v_user is null or not public.is_kadro_staff() then
    raise exception 'Organizer or admin role required';
  end if;

  select p.name into v_name
  from public.players p
  where p.id = p_player_id
    and p.auth_user_id is null;

  if v_name is null then
    raise exception 'Player not found or already linked to an account';
  end if;

  update public.player_invites i
  set expires_at = now()
  where i.player_id = p_player_id
    and i.used_at is null
    and i.expires_at > now();

  loop
    v_code := 'KADRO-' || upper(replace(gen_random_uuid()::text, '-', ''));
    exit when not exists (select 1 from public.player_invites i where i.code = v_code);
  end loop;

  insert into public.player_invites(
    code, player_id, player_name, created_by, expires_at
  ) values (
    v_code, p_player_id, v_name, v_user, v_expires
  );

  return query select v_code, p_player_id, v_name, v_expires;
end;
$function$;

REVOKE EXECUTE ON FUNCTION public.create_player_invite_v213(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_player_invite_v213(bigint) TO authenticated;
CREATE OR REPLACE FUNCTION public.redeem_player_invite_v2201(p_code text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $$
DECLARE
  me uuid := auth.uid();
  n integer;
  t timestamptz := clock_timestamp();
BEGIN
  IF me IS NULL THEN RETURN 'invalid'; END IF;
  -- Lock account first; serialize attempts and account linking.
  PERFORM 1 FROM public.app_users WHERE user_id=me AND player_id IS NULL FOR UPDATE;
  IF NOT FOUND THEN RETURN 'invalid'; END IF;
  INSERT INTO kadro_private.invite_attempts_v2201 AS a (user_id,window_start,attempts)
  VALUES (me,t,1)
  ON CONFLICT (user_id) DO UPDATE SET
    attempts=CASE WHEN a.window_start <= t-interval '15 minutes' THEN 1 ELSE least(a.attempts+1,6) END,
    window_start=CASE WHEN a.window_start <= t-interval '15 minutes' THEN t ELSE a.window_start END
  RETURNING attempts INTO n;
  IF n>5 THEN RETURN 'limited'; END IF;
  IF p_code IS NULL OR length(p_code)>64 THEN RETURN 'invalid'; END IF;
  -- Return status rather than raise so failed attempt counters commit.
  BEGIN
    PERFORM public.redeem_player_invite_v213(p_code);
  EXCEPTION WHEN raise_exception OR unique_violation THEN
    RETURN 'invalid';
  END;
  DELETE FROM kadro_private.invite_attempts_v2201 WHERE user_id=me;
  RETURN 'ok';
END $$;
REVOKE ALL ON FUNCTION public.redeem_player_invite_v2201(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.redeem_player_invite_v2201(text) TO authenticated;
-- The existing permissive self/staff policies still apply; add a restrictive guard.
DROP POLICY IF EXISTS attendance_open_match_v2201 ON public.match_attendance;
-- Separate policies because SELECT remains available for spectators.
DROP POLICY IF EXISTS attendance_open_insert_v2201 ON public.match_attendance;
CREATE POLICY attendance_open_insert_v2201 ON public.match_attendance AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (public.is_kadro_staff() OR EXISTS (SELECT 1 FROM public.matches m WHERE m.id=match_attendance.match_id AND NOT m.is_completed AND m.live_status='not_started'));
DROP POLICY IF EXISTS attendance_open_update_v2201 ON public.match_attendance;
CREATE POLICY attendance_open_update_v2201 ON public.match_attendance AS RESTRICTIVE FOR UPDATE TO authenticated
USING (public.is_kadro_staff() OR EXISTS (SELECT 1 FROM public.matches m WHERE m.id=match_attendance.match_id AND NOT m.is_completed AND m.live_status='not_started'))
WITH CHECK (public.is_kadro_staff() OR EXISTS (SELECT 1 FROM public.matches m WHERE m.id=match_attendance.match_id AND NOT m.is_completed AND m.live_status='not_started'));
DROP POLICY IF EXISTS attendance_open_delete_v2201 ON public.match_attendance;
CREATE POLICY attendance_open_delete_v2201 ON public.match_attendance AS RESTRICTIVE FOR DELETE TO authenticated
USING (public.is_kadro_staff() OR EXISTS (SELECT 1 FROM public.matches m WHERE m.id=match_attendance.match_id AND NOT m.is_completed AND m.live_status='not_started'));
COMMIT;
