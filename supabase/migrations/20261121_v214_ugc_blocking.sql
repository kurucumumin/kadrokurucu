-- KadroKurucu v2.14 - UGC uploader blocking for Google Play / App Store safety.
begin;

create table if not exists public.blocked_users (
  blocker_user_id uuid not null references auth.users(id) on delete cascade,
  blocked_user_id uuid not null references auth.users(id) on delete cascade,
  blocked_user_name text not null default 'Kullanıcı',
  created_at timestamptz not null default now(),
  primary key (blocker_user_id, blocked_user_id),
  check (blocker_user_id <> blocked_user_id)
);

create index if not exists blocked_users_blocked_idx
  on public.blocked_users(blocked_user_id);

alter table public.blocked_users enable row level security;
revoke all on table public.blocked_users from anon, authenticated;
grant select, insert, delete on table public.blocked_users to authenticated;

drop policy if exists blocked_users_select_own on public.blocked_users;
create policy blocked_users_select_own
on public.blocked_users for select
to authenticated
using (blocker_user_id = (select auth.uid()));

drop policy if exists blocked_users_insert_own on public.blocked_users;
create policy blocked_users_insert_own
on public.blocked_users for insert
to authenticated
with check (
  blocker_user_id = (select auth.uid())
  and blocked_user_id <> (select auth.uid())
);

drop policy if exists blocked_users_delete_own on public.blocked_users;
create policy blocked_users_delete_own
on public.blocked_users for delete
to authenticated
using (blocker_user_id = (select auth.uid()));

-- Block the authenticated owner of a goal-video object without exposing email/UID
-- in the client UI. The stored friendly name is snapshotted at block time.
create or replace function public.block_goal_video_uploader_v214(p_video_path text)
returns text
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  v_me uuid := (select auth.uid());
  v_owner_text text;
  v_owner uuid;
  v_name text := 'Kullanıcı';
begin
  if v_me is null then
    raise exception 'Authentication required';
  end if;

  select o.owner_id into v_owner_text
  from storage.objects o
  where o.bucket_id = 'goal-videos'
    and o.name = p_video_path
  limit 1;

  if v_owner_text is null or btrim(v_owner_text) = '' then
    raise exception 'Video uploader could not be resolved';
  end if;

  begin
    v_owner := v_owner_text::uuid;
  exception when invalid_text_representation then
    raise exception 'Video uploader is invalid';
  end;

  if v_owner = v_me then
    raise exception 'You cannot block yourself';
  end if;

  select coalesce(nullif(p.name, ''), 'Kullanıcı') into v_name
  from public.app_users au
  left join public.players p on p.id = au.player_id
  where au.user_id = v_owner
  limit 1;

  insert into public.blocked_users(
    blocker_user_id, blocked_user_id, blocked_user_name
  ) values (
    v_me, v_owner, coalesce(v_name, 'Kullanıcı')
  )
  on conflict (blocker_user_id, blocked_user_id) do nothing;

  return coalesce(v_name, 'Kullanıcı');
end;
$$;

revoke execute on function public.block_goal_video_uploader_v214(text) from public, anon;
grant execute on function public.block_goal_video_uploader_v214(text) to authenticated;

-- A blocked uploader's files must no longer be readable/signed for that viewer.
drop policy if exists "goal_videos_read_authenticated" on storage.objects;
create policy "goal_videos_read_authenticated"
on storage.objects for select
to authenticated
using (
  bucket_id = 'goal-videos'
  and not exists (
    select 1
    from public.blocked_users bu
    where bu.blocker_user_id = (select auth.uid())
      and bu.blocked_user_id::text = storage.objects.owner_id
  )
);

commit;
