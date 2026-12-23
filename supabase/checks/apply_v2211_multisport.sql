-- Additive foundation; no changes to legacy football tables or RPCs.
BEGIN;
CREATE TABLE IF NOT EXISTS public.sports (
  code text PRIMARY KEY CHECK (code IN ('football','basketball','volleyball')),
  label text NOT NULL
);
CREATE TABLE IF NOT EXISTS public.sport_positions (
  sport_code text NOT NULL REFERENCES public.sports(code),
  code text NOT NULL, label text NOT NULL, sort_order integer NOT NULL,
  PRIMARY KEY (sport_code,code)
);
CREATE TABLE IF NOT EXISTS public.sport_formats (
  sport_code text NOT NULL REFERENCES public.sports(code),
  players_per_team integer NOT NULL CHECK (players_per_team BETWEEN 2 AND 11),
  PRIMARY KEY (sport_code,players_per_team)
);
CREATE TABLE IF NOT EXISTS public.player_sports (
  player_id bigint NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  sport_code text NOT NULL CHECK (sport_code IN ('basketball','volleyball')),
  position_code text NOT NULL,
  rating numeric(2,1) CHECK (rating BETWEEN 0.5 AND 5 AND rating*2=trunc(rating*2)),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (player_id,sport_code),
  FOREIGN KEY (sport_code,position_code) REFERENCES public.sport_positions(sport_code,code)
);
INSERT INTO public.sports VALUES ('football','Futbol'),('basketball','Basketbol'),('volleyball','Voleybol') ON CONFLICT DO NOTHING;
INSERT INTO public.sport_formats VALUES ('football',6),('football',7),('football',8),('basketball',3),('basketball',5),('volleyball',2),('volleyball',4),('volleyball',6) ON CONFLICT DO NOTHING;
INSERT INTO public.sport_positions VALUES
 ('football','goalkeeper','Kaleci',1),('football','leftBack','Sol Bek',2),('football','centerBack','Stoper',3),('football','rightBack','Sağ Bek',4),('football','leftWing','Sol Açık',5),('football','midfield','Orta Saha',6),('football','rightWing','Sağ Açık',7),('football','striker','Forvet',8),
 ('basketball','pg','Oyun kurucu (PG)',1),('basketball','sg','Şutör gard (SG)',2),('basketball','sf','Kısa forvet (SF)',3),('basketball','pf','Uzun forvet (PF)',4),('basketball','c','Pivot (C)',5),
 ('volleyball','setter','Pasör',1),('volleyball','opposite','Pasör çaprazı',2),('volleyball','outside','Smaçör',3),('volleyball','middle','Orta oyuncu',4),('volleyball','libero','Libero',5) ON CONFLICT DO NOTHING;
ALTER TABLE public.sports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sport_positions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sport_formats ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_sports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.sports,public.sport_positions,public.sport_formats,public.player_sports FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.sports,public.sport_positions,public.sport_formats TO anon,authenticated;
GRANT SELECT ON public.player_sports TO authenticated;
GRANT INSERT (player_id,sport_code,position_code) ON public.player_sports TO authenticated;
GRANT UPDATE (position_code) ON public.player_sports TO authenticated;
DROP POLICY IF EXISTS v2211_sports_read ON public.sports;
CREATE POLICY v2211_sports_read ON public.sports FOR SELECT TO anon,authenticated USING (true);
DROP POLICY IF EXISTS v2211_positions_read ON public.sport_positions;
CREATE POLICY v2211_positions_read ON public.sport_positions FOR SELECT TO anon,authenticated USING (true);
DROP POLICY IF EXISTS v2211_formats_read ON public.sport_formats;
CREATE POLICY v2211_formats_read ON public.sport_formats FOR SELECT TO anon,authenticated USING (true);
DROP POLICY IF EXISTS v2211_profile_read ON public.player_sports;
CREATE POLICY v2211_profile_read ON public.player_sports FOR SELECT TO authenticated USING (player_id=(SELECT public.current_player_id()) OR (SELECT public.is_kadro_staff()));
DROP POLICY IF EXISTS v2211_profile_insert ON public.player_sports;
CREATE POLICY v2211_profile_insert ON public.player_sports FOR INSERT TO authenticated WITH CHECK (player_id=(SELECT public.current_player_id()) AND (SELECT auth.uid()) IS NOT NULL AND rating IS NULL);
DROP POLICY IF EXISTS v2211_profile_update ON public.player_sports;
CREATE POLICY v2211_profile_update ON public.player_sports FOR UPDATE TO authenticated USING (player_id=(SELECT public.current_player_id()) AND (SELECT auth.uid()) IS NOT NULL) WITH CHECK (player_id=(SELECT public.current_player_id()) AND (SELECT auth.uid()) IS NOT NULL);
COMMIT;
