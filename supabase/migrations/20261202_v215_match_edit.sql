begin;
create table if not exists public.match_edit_history (
 id bigint generated always as identity primary key,
 match_id text not null references public.matches(id) on delete cascade,
 editor_id uuid not null default auth.uid(),
 edited_at timestamptz not null default now(),
 action text not null,
 details jsonb not null
);
alter table public.match_edit_history enable row level security;
revoke all on public.match_edit_history from public, anon, authenticated;
grant select, insert on public.match_edit_history to authenticated;
grant usage on sequence public.match_edit_history_id_seq to authenticated;
create policy v215_history_select on public.match_edit_history for select to authenticated using (public.is_kadro_staff());
create policy v215_history_insert on public.match_edit_history for insert to authenticated with check (public.is_kadro_staff() and editor_id=auth.uid());
create or replace function public.swap_completed_match_players_v215(p_match_id text,p_first bigint,p_second bigint)
returns void language plpgsql security invoker set search_path='' as $$
declare a public.match_players%rowtype; b public.match_players%rowtype; m public.matches%rowtype; old_a integer; old_b integer; new_a integer; new_b integer;
begin
 if not public.is_kadro_staff() then raise exception 'Organizatör yetkisi gerekli'; end if;
 if p_first=p_second then raise exception 'İki farklı oyuncu seçin'; end if;
 select * into strict m from public.matches where id=p_match_id and is_completed for update;
 select * into strict a from public.match_players where match_id=p_match_id and player_snapshot_id=p_first for update;
 select * into strict b from public.match_players where match_id=p_match_id and player_snapshot_id=p_second for update;
 -- Keep unassigned score contributions, including own goals.
 select count(*) filter(where (event_type in ('goal','penalty_goal') and team='A') or (event_type='own_goal' and team='B')),count(*) filter(where (event_type in ('goal','penalty_goal') and team='B') or (event_type='own_goal' and team='A')) into old_a,old_b from public.match_events where match_id=p_match_id;
 if old_a>m.score_a or old_b>m.score_b then raise exception 'Önce mevcut skor/olay tutarsızlığını düzeltin'; end if;
 -- Swap player snapshots, not unique team/slot keys. Keep each player's goal tally.
 update public.match_players t set player_id=case when t.id=a.id then b.player_id else a.player_id end,player_snapshot_id=case when t.id=a.id then b.player_snapshot_id else a.player_snapshot_id end,player_name=case when t.id=a.id then b.player_name else a.player_name end,player_position=case when t.id=a.id then b.player_position else a.player_position end,player_rating=case when t.id=a.id then b.player_rating else a.player_rating end,goals=case when t.id=a.id then b.goals else a.goals end where t.match_id=p_match_id and t.id in (a.id,b.id);
 update public.match_events e set team=p.team from public.match_players p where e.match_id=p_match_id and p.match_id=e.match_id and p.player_snapshot_id=e.player_snapshot_id and e.player_snapshot_id in (p_first,p_second);
 -- No silent loss of assists or linked events; rollback if a link becomes invalid.
 if exists(select 1 from public.match_events e left join public.match_players p on p.match_id=e.match_id and p.player_snapshot_id=e.assist_player_snapshot_id where e.match_id=p_match_id and e.assist_player_snapshot_id is not null and (p.team is distinct from e.team)) then raise exception 'Takım değişimi asist bağlantısını bozuyor. Önce Sonucu Güncelle ekranında ilgili asisti düzeltin.'; end if;
 if exists(select 1 from public.match_events e left join public.match_players p on p.match_id=e.match_id and p.player_snapshot_id=e.related_player_snapshot_id where e.match_id=p_match_id and e.related_player_snapshot_id is not null and (p.team is null or (e.event_type='substitution' and p.team<>e.team) or (e.event_type in ('penalty_missed','penalty_saved') and p.team=e.team))) then raise exception 'Takım değişimi bağlı oyuncu olayını bozuyor. Önce ilgili olayı düzeltin.'; end if;
 select count(*) filter(where (event_type in ('goal','penalty_goal') and team='A') or (event_type='own_goal' and team='B')),count(*) filter(where (event_type in ('goal','penalty_goal') and team='B') or (event_type='own_goal' and team='A')) into new_a,new_b from public.match_events where match_id=p_match_id;
 update public.matches set score_a=m.score_a-old_a+new_a,score_b=m.score_b-old_b+new_b where id=p_match_id;
 insert into public.match_edit_history(match_id,action,details) values(p_match_id,'swap_players',jsonb_build_object('first',to_jsonb(a),'second',to_jsonb(b),'old_score',jsonb_build_array(m.score_a,m.score_b),'new_score',jsonb_build_array(m.score_a-old_a+new_a,m.score_b-old_b+new_b)));
end $$;
revoke execute on function public.swap_completed_match_players_v215(text,bigint,bigint) from public, anon;
grant execute on function public.swap_completed_match_players_v215(text,bigint,bigint) to authenticated;
commit;
