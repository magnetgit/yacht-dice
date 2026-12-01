-- 얻기 힘든 업적 (판수 말고 연승·기술·상황). 요트 8개 + 원카드 8개. (Supabase SQL Editor에서 한 번 실행)
-- 새 auto 기준: streak(요트 온라인 최다 연승), hard250(어려움 요트봇을 250점 이상으로 이김),
--               oc_streak(원카드 온라인 최다 연승), oc_w6(6명 이상 원카드 판 1등)
insert into public.achievements (id, game, kind, metric, threshold, name, descr, hidden, points, sort) values
  ('streak3',         'yacht',   'auto', 'streak',    3, '3연승',             '온라인 대전에서 3판 연속 1등 하기',                  false, 40,  80),
  ('streak5',         'yacht',   'auto', 'streak',    5, '멈출 수 없는 질주', '온라인 대전에서 5판 연속 1등 하기',                  true,  100, 81),
  ('hard_250',        'yacht',   'auto', 'hard250',   1, '봇 압살',           '어려움 요트봇을 250점 이상으로 이기기',              false, 40,  82),
  ('yacht_three',     'yacht',   'feat', null,     null, '요트 폭풍',         '한 판에서 요트를 세 번 굴리기',                      true,  80,  83),
  ('upper_master',    'yacht',   'feat', null,     null, '상단 장인',         '1~6 상단 여섯 칸을 모두 같은 눈 4개 이상으로 채우기', true,  60,  84),
  ('first_lstraight', 'yacht',   'feat', null,     null, '단번에 스트레이트', '첫 번째 굴림에서 바로 L. Straight 30점',             false, 20,  85),
  ('last_yacht',      'yacht',   'feat', null,     null, '마지막 한 수',      '마지막 12번째 칸을 요트 50점으로 채우기',            true,  30,  86),
  ('gut_feeling',     'yacht',   'feat', null,     null, '직감의 승부사',     '12칸 모두 첫 굴림에서 바로 기록하고 150점 넘기기',   true,  50,  87),
  ('oc_streak3',      'onecard', 'auto', 'oc_streak', 3, '원카드 3연승',      '원카드 온라인 대전에서 3판 연속 1등 하기',           false, 40,  270),
  ('oc_streak5',      'onecard', 'auto', 'oc_streak', 5, '카드판의 지배자',   '원카드 온라인 대전에서 5판 연속 1등 하기',           true,  100, 271),
  ('oc_w6',           'onecard', 'auto', 'oc_w6',     1, '대혼전의 승자',     '6명 이상 원카드 판에서 1등',                         false, 40,  272),
  ('oc_quick',        'onecard', 'feat', null,     null, '번개 승리',         '내 차례 5번 안에 카드를 모두 내고 이기기',           true,  50,  273),
  ('oc_comeback18',   'onecard', 'feat', null,     null, '벼랑 끝 역전',      '손패가 18장 이상이었다가 이기기',                    true,  60,  274),
  ('oc_bomb15',       'onecard', 'feat', null,     null, '대폭발',            '공격을 이어 붙여 한 사람에게 15장 이상 먹이기',      true,  40,  275),
  ('oc_finisher',     'onecard', 'feat', null,     null, '결정타',            '내 공격으로 다른 사람을 파산시키기',                 true,  30,  276)
on conflict (id) do update set game = excluded.game, kind = excluded.kind, metric = excluded.metric, threshold = excluded.threshold,
  name = excluded.name, descr = excluded.descr, hidden = excluded.hidden, points = excluded.points, sort = excluded.sort;

-- 업적 받기: 기존 기준 그대로 + 위의 새 기준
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
       -- 연승: 2명 이상 판을 시간순으로 놓고, 1등이 이어진 가장 긴 길이
       ys as (select rank, row_number() over (order by played_at) - row_number() over (partition by rank = 1 order by played_at) g
              from r where players >= 2),
       os as (select rank, row_number() over (order by played_at) - row_number() over (partition by rank = 1 order by played_at) g
              from orr where players >= 2),
       st as (select
         (select count(*) from r where rank = 1) as wins,
         (select count(*) from r) as games,
         greatest(coalesce((select max(score) from r), 0), coalesce((select max(score) from p), 0)) as best,
         (select count(*) from p where kind = 'bot' and result = 'win') as botw,
         (select count(*) from p where kind = 'bot' and result = 'win' and level = 'hard') as hardw,
         (select count(*) from p where kind = 'bot' and result = 'win' and level = 'hard' and score >= 250) as hard250,
         (select count(*) from r where rank = 1 and players >= 3) as bigw,
         (select count(*) from r where rank = 1 and players = 8) as w8,
         (select count(*) from r where rank = players and players >= 4) as last4,
         (select coalesce(max(n), 0) from (select count(*) n from ys where rank = 1 group by g) z) as streak,
         (select count(*) from orr where rank = 1) as oc_wins,
         (select count(*) from orr) as oc_games,
         (select count(*) from orr where rank = 1 and players >= 4) as oc_w4,
         (select count(*) from orr where rank = 1 and players >= 6) as oc_w6,
         (select count(*) from op where rank = 1) as oc_botw,
         (select count(*) from op where rank = 1 and level = 'hard') as oc_hardw,
         (select count(*) from orr where bankrupt) as oc_bust,
         (select coalesce(max(n), 0) from (select count(*) n from os where rank = 1 group by g) z) as oc_streak),
       ok as (
         select a.id from public.achievements a, st
         where (a.kind = 'feat' and a.id = any(coalesce(feats, '{}')))
            or (a.kind = 'auto' and (case a.metric when 'wins' then st.wins when 'games' then st.games when 'best' then st.best
                  when 'botw' then st.botw when 'hardw' then st.hardw when 'hard250' then st.hard250 when 'bigw' then st.bigw
                  when 'w8' then st.w8 when 'last4' then st.last4 when 'streak' then st.streak
                  when 'oc_wins' then st.oc_wins when 'oc_games' then st.oc_games when 'oc_w4' then st.oc_w4 when 'oc_w6' then st.oc_w6
                  when 'oc_botw' then st.oc_botw when 'oc_hardw' then st.oc_hardw when 'oc_bust' then st.oc_bust
                  when 'oc_streak' then st.oc_streak else 0 end) >= a.threshold)),
       ins as (insert into public.user_achievements (user_id, ach_id) select u, id from ok on conflict do nothing returning ach_id)
  select coalesce(json_agg(json_build_object('id', a.id, 'name', a.name, 'points', a.points, 'hidden', a.hidden) order by a.sort), '[]'::json)
    into res from ins join public.achievements a on a.id = ins.ach_id;
  return res;
end $$;
revoke execute on function public.claim_achievements(text[]) from public, anon;
grant execute on function public.claim_achievements(text[]) to authenticated;

select 'ACHHARD ' || count(*) as r from public.achievements where sort between 80 and 87 or sort between 270 and 276;
