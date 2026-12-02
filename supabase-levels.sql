-- 계정 레벨(2026-12-02): 경험치는 지금까지의 전적에서 계산한다(따로 쌓아 두지 않으므로 기존 유저도 자동 소급).
--  사람 대전(2명 이상): 1등 100, 그 외 50.  봇전: 승리 쉬움 15 / 보통 25 / 어려움 40, 패배 10, 하루 300까지.
--  레벨 L→L+1 에 100+50(L-1), 최고 50.  레벨업 포인트: 레벨당 20P, 5의 배수 레벨마다 +50P.
-- (Supabase SQL Editor에서 한 번 실행)
create or replace function public._xp(uid uuid) returns int
language sql stable security definer set search_path = '' as $$
  with h as (select coalesce(sum(case when rank = 1 then 100 else 50 end), 0)::int n from (
               select rank from public.results where user_id = uid and players >= 2
               union all select rank from public.oc_results where user_id = uid and players >= 2
               union all select rank from public.tg_results where user_id = uid and players >= 2) x),
       b as (select coalesce(sum(least(300, p)), 0)::int n from (
               select d, sum(p) p from (
                 select (created_at at time zone 'Asia/Seoul')::date d,
                        case when result = 'win' then (case level when 'easy' then 15 when 'normal' then 25 else 40 end) else 10 end p
                 from public.practice where user_id = uid and kind = 'bot'
                 union all
                 select (created_at at time zone 'Asia/Seoul')::date,
                        case when rank = 1 then (case level when 'easy' then 15 when 'normal' then 25 else 40 end) else 10 end
                 from public.oc_practice where user_id = uid
                 union all
                 select (created_at at time zone 'Asia/Seoul')::date,
                        case when rank = 1 then (case when bots = 0 then 15 else case level when 'easy' then 15 when 'normal' then 25 else 40 end end) else 10 end
                 from public.tg_practice where user_id = uid) y group by d) z)
  select h.n + b.n from h, b
$$;
revoke all on function public._xp(uuid) from public, anon, authenticated;

create or replace function public._level_of(xp int) returns int
language sql immutable set search_path = '' as $$
  select coalesce(max(l), 1)::int from generate_series(1, 50) l where 100 * (l - 1) + 25 * (l - 1) * (l - 2) <= xp
$$;

-- 내 레벨: 경험치, 레벨, 이 레벨의 시작·다음 레벨의 누적 경험치
create or replace function public.my_level() returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object('xp', x, 'level', l, 'base', 100 * (l - 1) + 25 * (l - 1) * (l - 2),
                           'next', case when l >= 50 then null else 100 * l + 25 * l * (l - 1) end)
  from (select x, public._level_of(x) l from (select public._xp(auth.uid()) x) a) b
$$;
revoke all on function public.my_level() from public, anon;
grant execute on function public.my_level() to authenticated;

-- 다른 사람들의 레벨(이름 옆 표시용)
create or replace function public.levels_of(ids uuid[]) returns table (user_id uuid, lv int)
language sql stable security definer set search_path = '' as $$
  select p.id, public._level_of(public._xp(p.id)) from public.profiles p where p.id = any (ids[1:60])
$$;
revoke all on function public.levels_of(uuid[]) from public;
grant execute on function public.levels_of(uuid[]) to anon, authenticated;

-- 포인트 계산에 레벨업 포인트를 더한다
create or replace function public._points(uid uuid) returns json
language sql stable security definer set search_path = '' as $$
  with yr as (select rank, players, played_at from public.results where user_id = uid),
       orr as (select rank, players, played_at from public.oc_results where user_id = uid),
       tgr as (select rank, players, played_at from public.tg_results where user_id = uid),
       y as (select count(*)::int g, count(*) filter (where rank = 1)::int w,
                    coalesce(sum(3 + case rank when 1 then 15 when 2 then (case when players >= 3 then 7 else 0 end)
                                     when 3 then (case when players >= 4 then 3 else 0 end) else 0 end), 0)::int p from yr),
       o as (select count(*)::int g, count(*) filter (where rank = 1)::int w,
                    coalesce(sum(3 + case rank when 1 then 15 when 2 then (case when players >= 3 then 7 else 0 end)
                                     when 3 then (case when players >= 4 then 3 else 0 end) else 0 end), 0)::int p from orr),
       d as (select count(distinct (played_at at time zone 'Asia/Seoul')::date)::int n from (select played_at from yr union all select played_at from orr union all select played_at from tgr) x),
       b as (select coalesce(sum(least(40, p)), 0)::int n from (
               select date_trunc('day', created_at at time zone 'Asia/Seoul') d,
                      sum(case level when 'easy' then 3 when 'normal' then 5 else 8 end) p
               from public.practice where user_id = uid and kind = 'bot' and result = 'win' group by 1) x),
       ob as (select coalesce(sum(least(40, p)), 0)::int n from (
               select date_trunc('day', created_at at time zone 'Asia/Seoul') d,
                      sum(case level when 'easy' then 3 when 'normal' then 5 else 8 end) p
               from public.oc_practice where user_id = uid and rank = 1 group by 1) x),
       a as (select coalesce(sum(ac.points), 0)::int n from public.user_achievements ua join public.achievements ac on ac.id = ua.ach_id where ua.user_id = uid),
       s as (select coalesce(sum(coalesce(o.paid, i.price)), 0)::int n from public.owned o join public.items i on i.id = o.item_id where o.user_id = uid),
       t as (select count(*)::int n from public.attendance where user_id = uid),
       tg as (select count(*)::int g, count(*) filter (where rank = 1)::int w,
                    coalesce(sum(3 + case rank when 1 then 15 when 2 then (case when players >= 3 then 7 else 0 end)
                                     when 3 then (case when players >= 4 then 3 else 0 end) else 0 end), 0)::int p from tgr),
       tgb as (select coalesce(sum(least(40, p)), 0)::int n from (
               select game, date_trunc('day', created_at at time zone 'Asia/Seoul') d,
                      sum(case when bots = 0 then 2 else case level when 'easy' then 3 when 'normal' then 5 else 8 end end) p
               from public.tg_practice where user_id = uid and rank = 1 group by 1, 2) x),
       lv as (select public._level_of(public._xp(uid)) l)
  select json_build_object(
    'wins', y.w, 'games', y.g, 'win_pts', y.p, 'bot_pts', b.n,
    'oc_wins', o.w, 'oc_games', o.g, 'oc_win_pts', o.p, 'oc_bot_pts', ob.n,
    'daily_pts', d.n * 10, 'ach_pts', a.n, 'spent', s.n,
    'att_days', t.n, 'att_pts', public._att_bonus(t.n),
    'tg_games', tg.g, 'tg_wins', tg.w, 'tg_win_pts', tg.p, 'tg_bot_pts', tgb.n,
    'level', lv.l, 'lv_pts', 20 * (lv.l - 1) + 50 * (lv.l / 5),
    'balance', y.p + o.p + d.n * 10 + b.n + ob.n + a.n + public._att_bonus(t.n) + tg.p + tgb.n + 20 * (lv.l - 1) + 50 * (lv.l / 5) - s.n)
  from y, o, d, b, ob, a, s, t, tg, tgb, lv
$$;
revoke all on function public._points(uuid) from public, anon, authenticated;

select 'LVL1' as tag, json_agg(json_build_object('n', p.username, 'xp', public._xp(p.id), 'lv', public._level_of(public._xp(p.id)), 'bal', public._points(p.id) ->> 'balance') order by public._xp(p.id) desc) as j
from (select id, username from public.profiles order by created_at limit 200) p;
