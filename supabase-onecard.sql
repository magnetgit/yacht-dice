-- 원카드: 기록, 봇전, 업적, 상점(카드 꾸미기), 순위 (Supabase SQL Editor에서 한 번 실행)
-- 요트 다이스와 같은 계정·포인트를 쓴다. 포인트 = 요트 + 원카드 기록에서 매번 계산.

-- 1) 대전 보고: 요트 다이스와 같은 방식. 로그인한 참가자 각자가 모두의 등수를 보고하고,
--    서로 다른 두 사람 이상이 똑같이 보고한 결과만 인정한다.
create table if not exists public.oc_reports (
  game_id text not null check (char_length(game_id) between 4 and 40),
  subject uuid not null references public.profiles (id) on delete cascade,
  reporter uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  rank smallint not null check (rank between 1 and 4),
  players smallint not null check (players between 2 and 4 and rank <= players),
  cards smallint not null check (cards between 0 and 60),
  bankrupt boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (game_id, subject, reporter)
);
alter table public.oc_reports enable row level security;
drop policy if exists "oc reports are public" on public.oc_reports;
create policy "oc reports are public" on public.oc_reports for select using (true);
drop policy if exists "oc report as yourself" on public.oc_reports;
create policy "oc report as yourself" on public.oc_reports for insert to authenticated with check (reporter = auth.uid());
revoke update, delete on public.oc_reports from anon, authenticated;
drop trigger if exists block_banned on public.oc_reports;
create trigger block_banned before insert on public.oc_reports for each row execute function public.block_banned();

create or replace view public.oc_results with (security_invoker = on) as
  select game_id, subject as user_id, rank, players, cards, bankrupt, min(created_at) as played_at
  from public.oc_reports
  group by game_id, subject, rank, players, cards, bankrupt
  having count(distinct reporter) >= 2;

-- 2) 봇전 기록 (본인만 보기)
create table if not exists public.oc_practice (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  game_key text not null check (char_length(game_key) between 4 and 60),
  level text not null check (level in ('easy', 'normal', 'hard')),
  bots smallint not null check (bots between 1 and 3),
  rank smallint not null check (rank between 1 and 4),
  cards smallint not null check (cards between 0 and 60),
  created_at timestamptz not null default now(),
  unique (user_id, game_key)
);
alter table public.oc_practice enable row level security;
drop policy if exists "own oc practice read" on public.oc_practice;
create policy "own oc practice read" on public.oc_practice for select to authenticated using (user_id = auth.uid());
drop policy if exists "own oc practice write" on public.oc_practice;
create policy "own oc practice write" on public.oc_practice for insert to authenticated with check (user_id = auth.uid());
revoke all on public.oc_practice from anon, authenticated;
grant select on public.oc_practice to authenticated;
grant insert (game_key, level, bots, rank, cards) on public.oc_practice to authenticated;
create or replace function public.oc_practice_pace() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.oc_practice where user_id = new.user_id and created_at > now() - interval '30 seconds') then
    raise exception 'too fast';
  end if;
  return new;
end $$;
drop trigger if exists oc_practice_pace on public.oc_practice;
create trigger oc_practice_pace before insert on public.oc_practice for each row execute function public.oc_practice_pace();
drop trigger if exists block_banned on public.oc_practice;
create trigger block_banned before insert on public.oc_practice for each row execute function public.block_banned();

-- 3) 카드 꾸미기: 카드 뒷면(cback)과 카드 앞면(cface)
alter table public.items drop constraint if exists items_kind_check;
alter table public.items add constraint items_kind_check check (kind in ('nick', 'title', 'dice', 'felt', 'cback', 'cface'));
alter table public.profiles add column if not exists eq_cback text references public.items (id) on delete set null;
alter table public.profiles add column if not exists eq_cface text references public.items (id) on delete set null;

create or replace function public.equip_item(slot text, item text) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid();
begin
  if u is null then raise exception 'login required'; end if;
  if slot not in ('nick', 'title', 'dice', 'felt', 'cback', 'cface') then raise exception 'bad slot'; end if;
  if item is not null and not exists (
       select 1 from public.owned o join public.items i on i.id = o.item_id
       where o.user_id = u and o.item_id = item and i.kind = slot) then
    raise exception 'not owned';
  end if;
  if slot = 'nick' then update public.profiles set eq_nick = item where id = u;
  elsif slot = 'title' then update public.profiles set eq_title = item where id = u;
  elsif slot = 'dice' then update public.profiles set eq_dice = item where id = u;
  elsif slot = 'felt' then update public.profiles set eq_felt = item where id = u;
  elsif slot = 'cback' then update public.profiles set eq_cback = item where id = u;
  else update public.profiles set eq_cface = item where id = u; end if;
end $$;

-- 원카드 화면용: 원카드 통산 승수와 장착 꾸미기
create or replace function public.oc_looks_of(ids uuid[])
returns table (user_id uuid, wins int, nick jsonb, title jsonb, cback jsonb, cface jsonb)
language sql stable set search_path = '' as $$
  select p.id,
         (select count(*) from public.oc_results r where r.user_id = p.id and r.rank = 1)::int,
         n.data, t.data, b.data, f.data
  from public.profiles p
  left join public.items n on n.id = p.eq_nick
  left join public.items t on t.id = p.eq_title
  left join public.items b on b.id = p.eq_cback
  left join public.items f on f.id = p.eq_cface
  where p.id = any(ids)
$$;
grant execute on function public.oc_looks_of(uuid[]) to anon, authenticated;

insert into public.items (id, kind, name, price, data, sort) values
  ('cb_navy',    'cback', '네이비 클래식',   20, '{"a":"#1f3a6b","b":"#13264a","line":"#c9d6ee","pat":"diamond"}', 100),
  ('cb_forest',  'cback', '포레스트 그린',   20, '{"a":"#1f5a3f","b":"#103626","line":"#cfe8d8","pat":"diamond"}', 101),
  ('cb_plum',    'cback', '플럼 체크',       40, '{"a":"#5b2a5e","b":"#391838","line":"#f0cfe9","pat":"check"}', 102),
  ('cb_mint',    'cback', '민트 도트',       40, '{"a":"#38a89a","b":"#1f7468","line":"#eafff9","pat":"dots"}', 103),
  ('cb_noir',    'cback', '느와르 골드',     90, '{"a":"#1c1c1f","b":"#0b0b0d","line":"#d9b45a","pat":"deco","fx":"sheen"}', 110),
  ('cb_royal',   'cback', '로열 문장',      140, '{"a":"#7a1022","b":"#4a0812","line":"#f3d27a","pat":"crest","fx":"sheen"}', 111),
  ('cb_galaxy',  'cback', '은하수',         200, '{"a":"#2a1856","b":"#05030f","line":"#e9dcff","pat":"stars","fx":"stars"}', 120),
  ('cb_dragon',  'cback', '황금 용',        260, '{"a":"#3a0d0d","b":"#120303","line":"#ffcf5a","pat":"dragon","fx":"gold"}', 121),
  ('cf_ivory',   'cface', '아이보리',        20, '{"bg":"#fbf4e2","ink":"#1f2328","red":"#b3261e"}', 130),
  ('cf_mint',    'cface', '민트 페이퍼',     30, '{"bg":"#e8f7f1","ink":"#173a33","red":"#c2473c"}', 131),
  ('cf_night',   'cface', '미드나이트',      80, '{"bg":"#1d2330","ink":"#eef2fb","red":"#ff7b72"}', 140),
  ('cf_four',    'cface', '네 가지 색',      80, '{"bg":"#ffffff","ink":"#1f2328","red":"#c62828","four":true}', 141),
  ('cf_gold',    'cface', '골드 포일',      180, '{"bg":"#fff6da","ink":"#3d2a05","red":"#9b2914","fx":"gold"}', 150),
  ('cf_holo',    'cface', '홀로그램',       240, '{"bg":"#f7f5ff","ink":"#2b2540","red":"#c2185b","fx":"holo"}', 151)
on conflict (id) do update set kind = excluded.kind, name = excluded.name, price = excluded.price, data = excluded.data, sort = excluded.sort;

-- 4) 업적 (원카드). 요트와 같은 표에 넣고, 이름 앞의 game 칸으로 나눈다
alter table public.achievements add column if not exists game text not null default 'yacht';
insert into public.achievements (id, kind, metric, threshold, name, descr, hidden, points, sort, game) values
  ('oc_first_win','auto','oc_wins',  1,  '첫 원카드',        '원카드 온라인 대전에서 처음으로 1등 하기',      false, 10, 210, 'onecard'),
  ('oc_wins_10', 'auto', 'oc_wins',  10, '패를 읽는 자',     '원카드 온라인 대전에서 1등 10번',               false, 30, 211, 'onecard'),
  ('oc_wins_30', 'auto', 'oc_wins',  30, '카드의 달인',      '원카드 온라인 대전에서 1등 30번',               false, 60, 212, 'onecard'),
  ('oc_games_10','auto', 'oc_games', 10, '원카드 단골',      '원카드 온라인 대전 10판 하기',                  false, 10, 220, 'onecard'),
  ('oc_games_50','auto', 'oc_games', 50, '카드 테이블 터줏대감','원카드 온라인 대전 50판 하기',               false, 30, 221, 'onecard'),
  ('oc_full_win','auto', 'oc_w4',    1,  '넷 중의 하나',     '4명이 꽉 찬 원카드 판에서 1등',                 false, 15, 222, 'onecard'),
  ('oc_bot_hard','auto', 'oc_hardw', 1,  '카드봇 정복',      '어려움 카드봇이 있는 판에서 1등',               false, 15, 230, 'onecard'),
  ('oc_bot_10',  'auto', 'oc_botw',  10, '봇 사냥꾼(카드)',  '봇전에서 1등 10번',                             false, 15, 231, 'onecard'),
  ('oc_bust',    'auto', 'oc_bust',  1,  '파산 신청',        '손패 20장으로 파산하기',                        true,  5,  240, 'onecard'),
  ('oc_attack10','feat', null, null,     '폭탄 배달',        '공격을 이어 붙여 한 사람에게 10장 이상 먹이기',  false, 10, 250, 'onecard'),
  ('oc_counter3','feat', null, null,     '받아치기 장인',    '한 판에서 공격 카드로 3번 받아치기',             false, 10, 251, 'onecard'),
  ('oc_catch',   'feat', null, null,     '매의 눈',          '라스트 카드를 안 외친 사람 잡아내기',            false, 10, 252, 'onecard'),
  ('oc_king3',   'feat', null, null,     '왕의 행진',        '한 턴에 K를 세 장 이어서 내기',                  true,  20, 260, 'onecard'),
  ('oc_joker_end','feat', null, null,    '마지막은 조커',    '조커를 마지막 카드로 내고 이기기',               true,  20, 261, 'onecard'),
  ('oc_comeback','feat', null, null,     '기적의 역전',      '손패가 15장 이상이었다가 이기기',                true,  30, 262, 'onecard'),
  ('oc_clean',   'feat', null, null,     '한 장도 안 먹고',  '카드를 한 장도 먹지 않고 이기기',                true,  25, 263, 'onecard'),
  ('oc_block',   'feat', null, null,     '방패',             '3으로 2 공격 막아내기',                          false, 5,  264, 'onecard'),
  ('oc_seven5',  'feat', null, null,     '무늬 마술사',      '한 판에서 7로 무늬를 5번 바꾸기',                true,  15, 265, 'onecard')
on conflict (id) do update set kind = excluded.kind, metric = excluded.metric, threshold = excluded.threshold,
  name = excluded.name, descr = excluded.descr, hidden = excluded.hidden, points = excluded.points, sort = excluded.sort, game = excluded.game;

-- 업적 받기: 원카드 기록도 본다 (요트 부분은 그대로)
create or replace function public.claim_achievements(feats text[]) returns json
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); res json;
begin
  if u is null or not exists (select 1 from public.profiles where id = u) then return '[]'::json; end if;
  if public.is_banned_now() then return '[]'::json; end if;
  with r as (select * from public.results where user_id = u),
       p as (select * from public.practice where user_id = u),
       orr as (select * from public.oc_results where user_id = u),
       op as (select * from public.oc_practice where user_id = u),
       st as (select
         (select count(*) from r where rank = 1) as wins,
         (select count(*) from r) as games,
         greatest(coalesce((select max(score) from r), 0), coalesce((select max(score) from p), 0)) as best,
         (select count(*) from p where kind = 'bot' and result = 'win') as botw,
         (select count(*) from p where kind = 'bot' and result = 'win' and level = 'hard') as hardw,
         (select count(*) from r where rank = 1 and players >= 3) as bigw,
         (select count(*) from r where rank = 1 and players = 8) as w8,
         (select count(*) from r where rank = players and players >= 4) as last4,
         (select count(*) from orr where rank = 1) as oc_wins,
         (select count(*) from orr) as oc_games,
         (select count(*) from orr where rank = 1 and players = 4) as oc_w4,
         (select count(*) from op where rank = 1) as oc_botw,
         (select count(*) from op where rank = 1 and level = 'hard') as oc_hardw,
         (select count(*) from orr where bankrupt) as oc_bust),
       ok as (
         select a.id from public.achievements a, st
         where (a.kind = 'feat' and a.id = any(coalesce(feats, '{}')))
            or (a.kind = 'auto' and (case a.metric when 'wins' then st.wins when 'games' then st.games when 'best' then st.best
                  when 'botw' then st.botw when 'hardw' then st.hardw when 'bigw' then st.bigw when 'w8' then st.w8
                  when 'last4' then st.last4 when 'oc_wins' then st.oc_wins when 'oc_games' then st.oc_games
                  when 'oc_w4' then st.oc_w4 when 'oc_botw' then st.oc_botw when 'oc_hardw' then st.oc_hardw
                  when 'oc_bust' then st.oc_bust else 0 end) >= a.threshold)),
       ins as (insert into public.user_achievements (user_id, ach_id) select u, id from ok on conflict do nothing returning ach_id)
  select coalesce(json_agg(json_build_object('id', a.id, 'name', a.name, 'points', a.points, 'hidden', a.hidden) order by a.sort), '[]'::json)
    into res from ins join public.achievements a on a.id = ins.ach_id;
  return res;
end $$;
revoke execute on function public.claim_achievements(text[]) from public, anon;
grant execute on function public.claim_achievements(text[]) to authenticated;

-- 5) 포인트: 요트 + 원카드 (원카드 1등 10점, 원카드 봇전 1등은 쉬움 1·보통 2·어려움 3, 하루 최대 10)
create or replace function public._points(uid uuid) returns json
language sql stable security definer set search_path = '' as $$
  with w as (select count(*)::int n from public.results where user_id = uid and rank = 1),
       b as (select coalesce(sum(least(10, p)), 0)::int n from (
               select date_trunc('day', created_at at time zone 'Asia/Seoul') d,
                      sum(case level when 'easy' then 1 when 'normal' then 2 else 3 end) p
               from public.practice where user_id = uid and kind = 'bot' and result = 'win' group by 1) x),
       ow as (select count(*)::int n from public.oc_results where user_id = uid and rank = 1),
       ob as (select coalesce(sum(least(10, p)), 0)::int n from (
               select date_trunc('day', created_at at time zone 'Asia/Seoul') d,
                      sum(case level when 'easy' then 1 when 'normal' then 2 else 3 end) p
               from public.oc_practice where user_id = uid and rank = 1 group by 1) x),
       a as (select coalesce(sum(ac.points), 0)::int n from public.user_achievements ua join public.achievements ac on ac.id = ua.ach_id where ua.user_id = uid),
       s as (select coalesce(sum(i.price), 0)::int n from public.owned o join public.items i on i.id = o.item_id where o.user_id = uid)
  select json_build_object('wins', w.n, 'win_pts', w.n * 10, 'bot_pts', b.n, 'oc_wins', ow.n, 'oc_win_pts', ow.n * 10, 'oc_bot_pts', ob.n,
         'ach_pts', a.n, 'spent', s.n, 'balance', w.n * 10 + b.n + ow.n * 10 + ob.n + a.n - s.n)
  from w, b, ow, ob, a, s
$$;
revoke all on function public._points(uuid) from public, anon, authenticated;

-- 6) 순위: 1등 횟수 (같으면 평균 등수가 낮은 사람, 판 수가 많은 사람)
create or replace function public.oc_leaderboard(period text)
returns table (user_id uuid, name text, wins int, games int, avg_rank numeric, first_at timestamptz)
language sql stable set search_path = '' as $$
  with r as (select x.* from public.oc_results x where x.played_at >= public.period_start(period))
  select p.id, coalesce(p.nick, p.username),
         (count(*) filter (where r.rank = 1))::int,
         count(*)::int,
         round(avg(r.rank), 2),
         min(r.played_at) filter (where r.rank = 1)
  from r join public.profiles p on p.id = r.user_id
  group by p.id
  order by 3 desc, 5 asc, 4 desc, 6 asc nulls last, 2 asc
  limit 10
$$;
grant execute on function public.oc_leaderboard(text) to anon, authenticated;

-- 7) 프로필 (원카드 부분): 통산 전적과 최근 10판
create or replace function public.oc_profile(uid uuid) returns json
language sql stable set search_path = '' as $$
  with r as (select * from public.oc_results where user_id = uid)
  select json_build_object(
    'games', (select count(*) from r),
    'wins', (select count(*) from r where rank = 1),
    'avg_rank', (select round(avg(rank), 2) from r),
    'busts', (select count(*) from r where bankrupt),
    'last_played', (select max(played_at) from r),
    'recent', (select coalesce(json_agg(t order by t.played_at desc), '[]'::json) from
             (select rank, players, cards, bankrupt, played_at from r order by played_at desc limit 10) t))
$$;
grant execute on function public.oc_profile(uuid) to anon, authenticated;

-- 8) 내 봇전 기록 (본인만)
create or replace function public.oc_my_practice() returns json
language sql stable set search_path = '' as $$
  with b as (select * from public.oc_practice where user_id = auth.uid())
  select json_build_object(
    'games', (select count(*) from b),
    'wins', (select count(*) from b where rank = 1),
    'by_level', (select coalesce(json_object_agg(level, json_build_object('games', g, 'wins', w)), '{}'::json) from
       (select level, count(*) g, count(*) filter (where rank = 1) w from b group by level) x),
    'recent', (select coalesce(json_agg(t order by t.created_at desc), '[]'::json) from
       (select level, bots, rank, cards, created_at from b order by created_at desc limit 10) t))
$$;
grant execute on function public.oc_my_practice() to authenticated;

-- 9) 읽기·쓰기 권한 (요트의 reports/results와 같게)
grant select on public.oc_reports to anon, authenticated;
grant insert (game_id, subject, rank, players, cards, bankrupt) on public.oc_reports to authenticated;
grant select on public.oc_results to anon, authenticated;
