-- KadroKurucu v2.14 - Supabase advisor hardening
begin;

-- Trigger helper should not inherit a caller-controlled search_path.
alter function public.set_updated_at() set search_path = public;

-- Helper SECURITY DEFINER functions are used by RLS and authenticated app flows.
-- They should never be callable by anonymous/public callers.
revoke execute on function public.current_player_id() from public, anon;
revoke execute on function public.is_kadro_admin() from public, anon;
revoke execute on function public.is_kadro_staff() from public, anon;
grant execute on function public.current_player_id() to authenticated;
grant execute on function public.is_kadro_admin() to authenticated;
grant execute on function public.is_kadro_staff() to authenticated;

-- Keep app_users policy efficient by initializing auth.uid() once per statement.
drop policy if exists "app_users_select_own_or_admin" on public.app_users;
create policy "app_users_select_own_or_admin"
on public.app_users for select
to authenticated
using (
  user_id = (select auth.uid())
  or public.is_kadro_admin()
);

-- Cover foreign keys that participate in deletes / common filtering.
create index if not exists content_reports_match_id_idx
  on public.content_reports(match_id)
  where match_id is not null;
create index if not exists match_mvp_votes_voter_user_id_idx
  on public.match_mvp_votes(voter_user_id);
create index if not exists notifications_match_id_idx
  on public.notifications(match_id)
  where match_id is not null;
create index if not exists player_invites_created_by_idx
  on public.player_invites(created_by);
create index if not exists player_invites_used_by_idx
  on public.player_invites(used_by)
  where used_by is not null;

commit;
