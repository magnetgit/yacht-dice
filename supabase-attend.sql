-- 출석: 로그인하고 들어온 날을 하루 한 번 기록하고, 누적 출석일이 기준에 닿으면 보너스 포인트 (Supabase SQL Editor에서 한 번 실행)
-- 날짜는 서버가 한국 시간으로 정한다. 기록은 attend()로만 넣을 수 있다.
create table if not exists public.attendance (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  primary key (user_id, day)
);
alter table public.attendance enable row level security;
drop policy if exists "own attendance read" on public.attendance;
create policy "own attendance read" on public.attendance for select to authenticated using (user_id = (select auth.uid()));
revoke insert, update, delete, truncate on public.attendance from anon, authenticated;
grant select on public.attendance to authenticated;

-- 누적 n일까지 받은 보너스 합계: 3일 30, 7일 70, 15일 150, 30일 300, 50일 400, 100일 800, 그 뒤 50일마다 400
create or replace function public._att_bonus(n int) returns int
language sql immutable set search_path = '' as $$
  select (case when n >= 3 then 30 else 0 end) + (case when n >= 7 then 70 else 0 end)
       + (case when n >= 15 then 150 else 0 end) + (case when n >= 30 then 300 else 0 end)
       + (case when n >= 50 then 400 else 0 end) + (case when n >= 100 then 800 else 0 end)
       + (case when n >= 150 then ((n - 100) / 50) * 400 else 0 end)
$$;

-- 오늘 출석 (여러 번 불러도 하루 한 번만 기록). days: 누적 출석일, new: 오늘 처음, bonus: 오늘 받은 보너스, next_at/next_pts: 다음 보너스
create or replace function public.attend() returns json
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); d date := (now() at time zone 'Asia/Seoul')::date; ins int; n int; nx int;
begin
  if u is null or not exists (select 1 from public.profiles where id = u) then raise exception 'login required'; end if;
  insert into public.attendance (user_id, day) values (u, d) on conflict do nothing;
  get diagnostics ins = row_count;
  select count(*) into n from public.attendance where user_id = u;
  select min(x) into nx from generate_series(n + 1, n + 60) x where public._att_bonus(x) > public._att_bonus(n);
  return json_build_object('days', n, 'new', ins > 0,
    'bonus', case when ins > 0 then public._att_bonus(n) - public._att_bonus(n - 1) else 0 end,
    'next_at', nx, 'next_pts', public._att_bonus(nx) - public._att_bonus(nx - 1));
end $$;
revoke all on function public.attend() from public, anon;
grant execute on function public.attend() to authenticated;

-- 포인트 계산에 출석 보너스를 더한다 (나머지는 그대로)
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
       b as (select coalesce(sum(least(20, p)), 0)::int n from (
               select date_trunc('day', created_at at time zone 'Asia/Seoul') d,
                      sum(case level when 'easy' then 2 when 'normal' then 3 else 5 end) p
               from public.practice where user_id = uid and kind = 'bot' and result = 'win' group by 1) x),
       ob as (select coalesce(sum(least(20, p)), 0)::int n from (
               select date_trunc('day', created_at at time zone 'Asia/Seoul') d,
                      sum(case level when 'easy' then 2 when 'normal' then 3 else 5 end) p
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

select public._att_bonus(2) b2, public._att_bonus(3) b3, public._att_bonus(7) b7, public._att_bonus(100) b100, public._att_bonus(149) b149, public._att_bonus(150) b150;
