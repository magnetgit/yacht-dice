-- 블랙잭·홀덤 공통 기록: 원카드와 같은 방식 (서로 다른 두 사람 이상이 똑같이 보고한 결과만 인정). 포인트에도 더한다.
create table if not exists public.tg_reports (
  game text not null check (game in ('blackjack', 'holdem')),
  game_id text not null check (char_length(game_id) between 4 and 40),
  subject uuid not null references public.profiles (id) on delete cascade,
  reporter uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  rank smallint not null check (rank between 1 and 4),
  players smallint not null check (players between 2 and 4 and rank <= players),
  chips int not null check (chips between 0 and 10000000),
  created_at timestamptz not null default now(),
  primary key (game, game_id, subject, reporter)
);
alter table public.tg_reports enable row level security;
drop policy if exists "tg reports are public" on public.tg_reports;
create policy "tg reports are public" on public.tg_reports for select using (true);
drop policy if exists "tg report as yourself" on public.tg_reports;
create policy "tg report as yourself" on public.tg_reports for insert to authenticated with check (reporter = (select auth.uid()));
revoke all on public.tg_reports from anon, authenticated;
grant select on public.tg_reports to anon, authenticated;
grant insert (game, game_id, subject, rank, players, chips) on public.tg_reports to authenticated;
drop trigger if exists block_banned on public.tg_reports;
create trigger block_banned before insert on public.tg_reports for each row execute function public.block_banned();
create index if not exists tg_reports_subject_idx on public.tg_reports (subject);

create or replace view public.tg_results with (security_invoker = on) as
  select game, game_id, subject as user_id, rank, players, chips, min(created_at) as played_at
  from public.tg_reports group by game, game_id, subject, rank, players, chips
  having count(distinct reporter) >= 2;
grant select on public.tg_results to anon, authenticated;

create table if not exists public.tg_practice (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  game text not null check (game in ('blackjack', 'holdem')),
  game_key text not null check (char_length(game_key) between 4 and 60),
  level text not null check (level in ('easy', 'normal', 'hard')),
  bots smallint not null check (bots between 0 and 3),
  rank smallint not null check (rank between 1 and 4),
  chips int not null check (chips between 0 and 10000000),
  created_at timestamptz not null default now(),
  unique (user_id, game, game_key)
);
alter table public.tg_practice enable row level security;
drop policy if exists "own tg practice read" on public.tg_practice;
create policy "own tg practice read" on public.tg_practice for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "own tg practice write" on public.tg_practice;
create policy "own tg practice write" on public.tg_practice for insert to authenticated with check (user_id = (select auth.uid()));
revoke all on public.tg_practice from anon, authenticated;
grant select on public.tg_practice to authenticated;
grant insert (game, game_key, level, bots, rank, chips) on public.tg_practice to authenticated;
create or replace function public.tg_practice_pace() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.tg_practice where user_id = new.user_id and created_at > now() - interval '30 seconds') then
    raise exception 'too fast';
  end if;
  return new;
end $$;
drop trigger if exists tg_practice_pace on public.tg_practice;
create trigger tg_practice_pace before insert on public.tg_practice for each row execute function public.tg_practice_pace();
drop trigger if exists block_banned on public.tg_practice;
create trigger block_banned before insert on public.tg_practice for each row execute function public.block_banned();

-- 포인트: 블랙잭·홀덤 대전(참가 3P, 1등 +15P, 2등 +7P(3명 이상), 3등 +3P(4명))과 봇전(쉬움 3·보통 5·어려움 8, 딜러와만 하면 2, 게임마다 하루 40P)을 더한다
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
               from public.tg_practice where user_id = uid and rank = 1 group by 1, 2) x)
  select json_build_object(
    'wins', y.w, 'games', y.g, 'win_pts', y.p, 'bot_pts', b.n,
    'oc_wins', o.w, 'oc_games', o.g, 'oc_win_pts', o.p, 'oc_bot_pts', ob.n,
    'daily_pts', d.n * 10, 'ach_pts', a.n, 'spent', s.n,
    'att_days', t.n, 'att_pts', public._att_bonus(t.n),
    'tg_games', tg.g, 'tg_wins', tg.w, 'tg_win_pts', tg.p, 'tg_bot_pts', tgb.n,
    'balance', y.p + o.p + d.n * 10 + b.n + ob.n + a.n + public._att_bonus(t.n) + tg.p + tgb.n - s.n)
  from y, o, d, b, ob, a, s, t, tg, tgb
$$;
revoke all on function public._points(uuid) from public, anon, authenticated;
select 'TG ok ' || (public._points((select id from public.profiles limit 1)) ->> 'tg_games') as r;
