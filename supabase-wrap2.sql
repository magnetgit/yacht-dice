-- 연말 결산 추가분: 원카드, 출석, 업적, 꾸미기·포인트 (Supabase SQL Editor에서 한 번 실행)
-- 기존 wrap()은 그대로 두고, 화면이 wrap_more()를 함께 불러 합친다. 로그인했으면 "나의" 기록도 함께.
create or replace function public.wrap_more(yr int) returns json
language plpgsql stable security definer set search_path = '' as $$
declare
  t0 timestamptz := make_timestamptz(yr, 1, 1, 0, 0, 0, 'Asia/Seoul');
  t1 timestamptz := make_timestamptz(yr + 1, 1, 1, 0, 0, 0, 'Asia/Seoul');
  d0 date := make_date(yr, 1, 1); d1 date := make_date(yr + 1, 1, 1);
  u uuid := auth.uid();
  users numeric := greatest((select count(*) from public.profiles), 1);
  res json;
begin
  if yr < 2026 or yr > 2100 then return null; end if;
  with nm as (select id, coalesce(nick, username) as nm from public.profiles),
       oc as (select * from public.oc_results where played_at >= t0 and played_at < t1),
       ocp as (select user_id, count(*)::int g, (count(*) filter (where rank = 1))::int w from oc group by 1),
       att as (select user_id, count(*)::int n from public.attendance where day >= d0 and day < d1 group by 1),
       ua as (select * from public.user_achievements where at >= t0 and at < t1),
       held as (select ach_id, count(*)::int k from public.user_achievements group by 1),
       buy as (select o.*, i.name, i.kind from public.owned o join public.items i on i.id = o.item_id where o.bought_at >= t0 and o.bought_at < t1)
  select json_build_object(
    'oc_games', (select count(distinct game_id) from oc),
    'oc_bot_games', (select count(*) from public.oc_practice where created_at >= t0 and created_at < t1),
    'oc_king', (select row_to_json(t) from (select p.user_id, n.nm, p.w, p.g from ocp p join nm n on n.id = p.user_id where p.w > 0 order by p.w desc, p.g asc limit 1) t),
    'att_total', (select coalesce(sum(n), 0) from att),
    'att_people', (select count(*) from att),
    'att_top', (select coalesce(json_agg(t), '[]'::json) from (select a.user_id, n.nm, a.n from att a join nm n on n.id = a.user_id order by a.n desc limit 3) t),
    'ach_total', (select count(*) from ua),
    'ach_rare', (select row_to_json(t) from (
        select a.name, h.k, round(100 * h.k / users, 1) as pct,
               (select json_agg(n.nm) from (select x.user_id from ua x where x.ach_id = a.id order by x.at limit 3) f join nm n on n.id = f.user_id) as who
        from public.achievements a join held h on h.ach_id = a.id
        where exists (select 1 from ua x where x.ach_id = a.id)
        order by h.k asc, a.points desc limit 1) t),
    'buys', (select count(*) from buy),
    'spent', (select coalesce(sum(coalesce(paid, 0)), 0) from buy),
    'hot_item', (select row_to_json(t) from (select name, kind, count(*)::int n from buy group by name, kind order by 3 desc, 1 limit 1) t),
    'me', case when u is null or not exists (select 1 from public.profiles where id = u) then null else json_build_object(
        'oc_g', coalesce((select g from ocp where user_id = u), 0),
        'oc_w', coalesce((select w from ocp where user_id = u), 0),
        'att', coalesce((select n from att where user_id = u), 0),
        'att_rank', (select rk from (select user_id, rank() over (order by n desc)::int rk from att) z where user_id = u),
        'items', (select count(*) from public.owned where user_id = u),
        'titles', (select count(*) from public.owned o join public.items i on i.id = o.item_id where o.user_id = u and i.kind = 'title'),
        'title', (select i.name from public.profiles p join public.items i on i.id = p.eq_title where p.id = u),
        'points', (public._points(u) ->> 'balance')::int,
        'rare', (select row_to_json(t) from (select a.name, round(100 * h.k / users, 1) as pct from ua x join public.achievements a on a.id = x.ach_id join held h on h.ach_id = a.id
                 where x.user_id = u order by h.k asc limit 1) t)) end
  ) into res;
  return res;
end $$;
revoke all on function public.wrap_more(int) from public;
grant execute on function public.wrap_more(int) to anon, authenticated;

select left(public.wrap_more(2026)::text, 900) as preview;
