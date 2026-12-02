-- 블랙잭·홀덤 업적 (게임마다 10개). auto는 대전 기록(tg_results)으로, feat는 게임 화면이 알려 준다.
alter table public.achievements drop constraint if exists achievements_game_check;
insert into public.achievements (id, game, kind, metric, threshold, name, descr, hidden, points, sort) values
  ('bj_first_win', 'blackjack', 'auto', 'bj_wins', 1, '첫 블랙잭 승리', '블랙잭 온라인 대전에서 처음으로 1등 하기', false, 10, 310),
  ('bj_wins_10', 'blackjack', 'auto', 'bj_wins', 10, '테이블의 단골', '블랙잭 온라인 대전에서 1등 10번', false, 30, 311),
  ('bj_natural', 'blackjack', 'feat', null, null, '블랙잭!', '처음 두 장으로 21 만들고 이기기', false, 5, 320),
  ('bj_21_3', 'blackjack', 'feat', null, null, '딱 21', '세 장 이상으로 정확히 21 만들기', false, 10, 321),
  ('bj_double_win', 'blackjack', 'feat', null, null, '두 배의 배짱', '더블을 하고 이기기', false, 10, 322),
  ('bj_allin_win', 'blackjack', 'feat', null, null, '전부 걸었다', '가진 칩을 모두 걸고(100칩 이상) 이기기', false, 20, 323),
  ('bj_2000', 'blackjack', 'feat', null, null, '칩 부자', '칩 2,000개 이상으로 게임 끝내기', false, 40, 324),
  ('bj_streak4', 'blackjack', 'feat', null, null, '4연승', '한 게임에서 4라운드 연속으로 이기기', true, 30, 330),
  ('bj_five', 'blackjack', 'feat', null, null, '다섯 장의 기적', '카드 5장 이상을 받고도 이기기', true, 30, 331),
  ('bj_perfect', 'blackjack', 'feat', null, null, '무패의 여섯 판', '6라운드 동안 한 번도 지지 않기', true, 50, 332),
  ('th_first_win', 'holdem', 'auto', 'th_wins', 1, '첫 홀덤 승리', '홀덤 온라인 대전에서 처음으로 1등 하기', false, 10, 410),
  ('th_wins_10', 'holdem', 'auto', 'th_wins', 10, '포커 페이스', '홀덤 온라인 대전에서 1등 10번', false, 30, 411),
  ('th_allin_win', 'holdem', 'feat', null, null, '올인의 맛', '올인한 판을 이기기', false, 10, 420),
  ('th_knock', 'holdem', 'feat', null, null, '자리 정리', '내가 이긴 판에서 누군가를 탈락시키기', false, 15, 421),
  ('th_bluff', 'holdem', 'feat', null, null, '말이 필요 없지', '한 게임에서 모두를 폴드시켜 3판 따기', false, 15, 422),
  ('th_fullhouse', 'holdem', 'feat', null, null, '집이 꽉 찼네', '풀 하우스 이상으로 판 이기기', false, 20, 423),
  ('th_bigpot', 'holdem', 'feat', null, null, '큰 판의 주인', '한 판에서 1,500칩 이상 따기', false, 30, 424),
  ('th_comeback', 'holdem', 'feat', null, null, '칩 한 줌의 역전', '칩이 200개 이하였다가 1등 하기', true, 50, 430),
  ('th_quads', 'holdem', 'feat', null, null, '네 장의 위엄', '포카드 이상으로 판 이기기', true, 60, 431),
  ('th_sflush', 'holdem', 'feat', null, null, '전설의 패', '스트레이트 플러시로 판 이기기', true, 100, 432)
on conflict (id) do update set game = excluded.game, kind = excluded.kind, metric = excluded.metric, threshold = excluded.threshold,
  name = excluded.name, descr = excluded.descr, hidden = excluded.hidden, points = excluded.points, sort = excluded.sort;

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
       tgr as (select * from public.tg_results where user_id = u),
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
         (select coalesce(max(n), 0) from (select count(*) n from os where rank = 1 group by g) z) as oc_streak,
         (select count(*) from tgr where game = 'blackjack' and rank = 1) as bj_wins,
         (select count(*) from tgr where game = 'holdem' and rank = 1) as th_wins),
       ok as (
         select a.id from public.achievements a, st
         where (a.kind = 'feat' and a.id = any(coalesce(feats, '{}')))
            or (a.kind = 'auto' and (case a.metric when 'wins' then st.wins when 'games' then st.games when 'best' then st.best
                  when 'botw' then st.botw when 'hardw' then st.hardw when 'hard250' then st.hard250 when 'bigw' then st.bigw
                  when 'w8' then st.w8 when 'last4' then st.last4 when 'streak' then st.streak
                  when 'oc_wins' then st.oc_wins when 'oc_games' then st.oc_games when 'oc_w4' then st.oc_w4 when 'oc_w6' then st.oc_w6
                  when 'oc_botw' then st.oc_botw when 'oc_hardw' then st.oc_hardw when 'oc_bust' then st.oc_bust
                  when 'oc_streak' then st.oc_streak when 'bj_wins' then st.bj_wins when 'th_wins' then st.th_wins else 0 end) >= a.threshold)),
       ins as (insert into public.user_achievements (user_id, ach_id) select u, id from ok on conflict do nothing returning ach_id)
  select coalesce(json_agg(json_build_object('id', a.id, 'name', a.name, 'points', a.points, 'hidden', a.hidden) order by a.sort), '[]'::json)
    into res from ins join public.achievements a on a.id = ins.ach_id;
  return res;
end $$;
revoke execute on function public.claim_achievements(text[]) from public, anon;
grant execute on function public.claim_achievements(text[]) to authenticated;

select 'TGACH ' || count(*) as r from public.achievements where game in ('blackjack','holdem');
