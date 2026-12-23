-- v3.0.2: shared equipment fund and attendance withdrawal. Run after v301 patches.
BEGIN;
CREATE SCHEMA IF NOT EXISTS kadro_private;
CREATE TABLE IF NOT EXISTS public.team_fund_pools (
  currency text PRIMARY KEY CHECK (currency IN ('TRY','EUR')),
  collected_cents bigint NOT NULL DEFAULT 0 CHECK (collected_cents >= 0),
  spent_cents bigint NOT NULL DEFAULT 0 CHECK (spent_cents >= 0 AND spent_cents <= collected_cents)
);
INSERT INTO public.team_fund_pools(currency) VALUES ('TRY'),('EUR') ON CONFLICT DO NOTHING;
CREATE TABLE IF NOT EXISTS public.team_fund_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  currency text NOT NULL REFERENCES public.team_fund_pools(currency),
  name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 100),
  target_cents bigint NOT NULL CHECK (target_cents BETWEEN 1 AND 1000000000),
  purchased_cents bigint CHECK (purchased_cents BETWEEN 1 AND 1000000000),
  purchased_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((purchased_cents IS NULL) = (purchased_at IS NULL))
);
CREATE TABLE IF NOT EXISTS public.team_fund_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  currency text NOT NULL REFERENCES public.team_fund_pools(currency),
  kind text NOT NULL CHECK (kind IN ('contribution','purchase')),
  amount_cents bigint NOT NULL CHECK (amount_cents BETWEEN 1 AND 1000000000),
  payer text CHECK (payer IS NULL OR char_length(btrim(payer)) BETWEEN 1 AND 100),
  item_id uuid REFERENCES public.team_fund_items(id),
  note text NOT NULL DEFAULT '' CHECK (char_length(note) <= 250),
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((kind='contribution' AND item_id IS NULL AND payer IS NOT NULL) OR (kind='purchase' AND item_id IS NOT NULL AND payer IS NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS team_fund_one_purchase_per_item ON public.team_fund_entries(item_id) WHERE kind='purchase';
CREATE INDEX IF NOT EXISTS team_fund_entry_currency_date ON public.team_fund_entries(currency,created_at DESC,id DESC);
CREATE INDEX IF NOT EXISTS team_fund_item_currency_date ON public.team_fund_items(currency,created_at DESC,id DESC);
ALTER TABLE public.team_fund_pools ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_fund_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_fund_entries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.team_fund_pools,public.team_fund_items,public.team_fund_entries FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.team_fund_pools,public.team_fund_items,public.team_fund_entries TO authenticated;
GRANT INSERT(currency,name,target_cents) ON public.team_fund_items TO authenticated;
GRANT INSERT(currency,kind,amount_cents,payer,item_id,note) ON public.team_fund_entries TO authenticated;
DROP POLICY IF EXISTS fund_pool_read ON public.team_fund_pools;
CREATE POLICY fund_pool_read ON public.team_fund_pools FOR SELECT TO authenticated USING ((SELECT auth.uid()) IS NOT NULL);
DROP POLICY IF EXISTS fund_item_read ON public.team_fund_items;
CREATE POLICY fund_item_read ON public.team_fund_items FOR SELECT TO authenticated USING ((SELECT auth.uid()) IS NOT NULL);
DROP POLICY IF EXISTS fund_item_insert ON public.team_fund_items;
CREATE POLICY fund_item_insert ON public.team_fund_items FOR INSERT TO authenticated WITH CHECK ((SELECT auth.uid()) IS NOT NULL AND (SELECT public.is_kadro_staff()));
DROP POLICY IF EXISTS fund_entry_read ON public.team_fund_entries;
CREATE POLICY fund_entry_read ON public.team_fund_entries FOR SELECT TO authenticated USING ((SELECT auth.uid()) IS NOT NULL AND (SELECT public.is_kadro_staff()));
DROP POLICY IF EXISTS fund_entry_insert ON public.team_fund_entries;
CREATE POLICY fund_entry_insert ON public.team_fund_entries FOR INSERT TO authenticated WITH CHECK (created_by=(SELECT auth.uid()) AND (SELECT public.is_kadro_staff()));

-- Internal trigger: the only application path that changes balances and purchase status.
-- Serialize transactions on the currency row, so simultaneous purchases cannot overspend.
CREATE OR REPLACE FUNCTION kadro_private.apply_team_fund_entry_v302()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE pool public.team_fund_pools%rowtype; item public.team_fund_items%rowtype;
BEGIN
 IF auth.uid() IS NULL OR NOT coalesce(public.is_kadro_staff(),false) OR NEW.created_by IS DISTINCT FROM auth.uid() THEN
   RAISE EXCEPTION 'Organizer required';
 END IF;
 SELECT * INTO STRICT pool FROM public.team_fund_pools WHERE currency=NEW.currency FOR UPDATE;
 IF NEW.kind='contribution' THEN
   UPDATE public.team_fund_pools SET collected_cents=collected_cents+NEW.amount_cents WHERE currency=NEW.currency;
 ELSIF NEW.kind='purchase' THEN
   SELECT * INTO STRICT item FROM public.team_fund_items WHERE id=NEW.item_id FOR UPDATE;
   IF item.currency<>NEW.currency OR item.purchased_at IS NOT NULL THEN RAISE EXCEPTION 'Invalid or already purchased item'; END IF;
   IF NEW.amount_cents>pool.collected_cents-pool.spent_cents THEN RAISE EXCEPTION 'FUND_INSUFFICIENT'; END IF;
   UPDATE public.team_fund_items SET purchased_cents=NEW.amount_cents,purchased_at=now() WHERE id=NEW.item_id;
   UPDATE public.team_fund_pools SET spent_cents=spent_cents+NEW.amount_cents WHERE currency=NEW.currency;
 ELSE RAISE EXCEPTION 'Invalid fund entry';
 END IF;
 RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION kadro_private.apply_team_fund_entry_v302() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS team_fund_apply_v302 ON public.team_fund_entries;
CREATE TRIGGER team_fund_apply_v302 AFTER INSERT ON public.team_fund_entries FOR EACH ROW EXECUTE FUNCTION kadro_private.apply_team_fund_entry_v302();

-- Attendance: existing self/staff policies retained; enforce deletion guard even on older databases.
GRANT DELETE ON public.match_attendance TO authenticated;
DROP POLICY IF EXISTS attendance_self_or_staff_delete ON public.match_attendance;
CREATE POLICY attendance_self_or_staff_delete ON public.match_attendance FOR DELETE TO authenticated
USING ((SELECT auth.uid()) IS NOT NULL AND ((SELECT public.is_kadro_staff()) OR player_id=(SELECT public.current_player_id())));
DROP POLICY IF EXISTS attendance_open_delete_v2201 ON public.match_attendance;
CREATE POLICY attendance_open_delete_v2201 ON public.match_attendance AS RESTRICTIVE FOR DELETE TO authenticated
USING ((SELECT public.is_kadro_staff()) OR EXISTS (SELECT 1 FROM public.matches m WHERE m.id=match_attendance.match_id AND NOT m.is_completed AND m.live_status='not_started'));
NOTIFY pgrst,'reload schema';
COMMIT;
