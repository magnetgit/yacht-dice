-- 1) 봇전 포인트 올리기: 이기면 쉬움 3P · 보통 5P · 어려움 8P (전에는 2·3·5), 하루 최대 40P (전에는 20P). 나머지 계산은 그대로.
create or replace function public._points(uid uuid) returns json
language sql stable security definer set search_path = '' as $$
  with yr as (select rank, players, played_at from public.results where user_id = uid),
       orr as (select rank, players, played_at from public.oc_results where user_id = uid),
       y as (select count(*)::int g, count(*) filter (where rank = 1)::int w,
                    coalesce(sum(3 + case rank when 1 then 15 when 2 then (case when players >= 3 then 7 else 0 end)
                                     when 3 then (case when players >= 4 then 3 else 0 end) else 0 end), 0)::int p from yr),
       o as (select count(*)::int g, count(*) filter (where rank = 1)::int w,
                    coalesce(sum(3 + case rank when 1 then 15 when 2 then (case when players >= 3 then 7 else 0 end)
                                     when 3 then (case when players >= 4 then 3 else 0 end) else 0 end), 0)::int p from orr),
       d as (select count(distinct (played_at at time zone 'Asia/Seoul')::date)::int n from (select played_at from yr union all select played_at from orr) x),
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
       t as (select count(*)::int n from public.attendance where user_id = uid)
  select json_build_object(
    'wins', y.w, 'games', y.g, 'win_pts', y.p, 'bot_pts', b.n,
    'oc_wins', o.w, 'oc_games', o.g, 'oc_win_pts', o.p, 'oc_bot_pts', ob.n,
    'daily_pts', d.n * 10, 'ach_pts', a.n, 'spent', s.n,
    'att_days', t.n, 'att_pts', public._att_bonus(t.n),
    'balance', y.p + o.p + d.n * 10 + b.n + ob.n + a.n + public._att_bonus(t.n) - s.n)
  from y, o, d, b, ob, a, s, t
$$;
revoke all on function public._points(uuid) from public, anon, authenticated;

-- 2) 일반 등급: 무늬·이펙트 없이 색만 다른 주사위
insert into public.items (id, kind, name, price, data, sort) values
  ('d_snow',  'dice', '스노우 화이트', 20, '{"bg":["#ffffff","#eceff3"],"pip":"#22262b","red":"#d23a2a","tier":"common"}'::jsonb, 1),
  ('d_sky',   'dice', '하늘색',       25, '{"bg":["#cfe9ff","#9ccdf5"],"pip":"#13314d","red":"#c0262d","tier":"common"}'::jsonb, 2),
  ('d_lemon', 'dice', '레몬',         25, '{"bg":["#fff4a8","#f5dc5c"],"pip":"#3a3004","red":"#b52a16","tier":"common"}'::jsonb, 3),
  ('d_lilac', 'dice', '라일락',       25, '{"bg":["#ead9ff","#c9adf2"],"pip":"#2e1a4d","red":"#b0215a","tier":"common"}'::jsonb, 4),
  ('d_cherry','dice', '체리',         30, '{"bg":["#e8536f","#c93a57"],"pip":"#ffffff","red":"#ffe36e","tier":"common"}'::jsonb, 5),
  ('d_char',  'dice', '차콜',         30, '{"bg":["#4a4f57","#2c3036"],"pip":"#f3f1ec","red":"#ff7a66","tier":"common"}'::jsonb, 6)
on conflict (id) do update set name = excluded.name, price = excluded.price, data = excluded.data;

select 'PTS ok ' || (select count(*) from public.items where data->>'tier' = 'common') as r;
