-- 레벨 전용 보상(2026-12-02): 포인트로는 살 수 없고, 그 레벨에 오르면 받는다. 컨셉 '별빛 → 초신성'.
-- data.lv = 필요한 레벨. claim_level_rewards() 가 이미 도달한 레벨의 보상을 모두 넣어 준다(기존 유저 소급 포함).
-- (Supabase SQL Editor에서 한 번 실행)
insert into public.items (id, kind, name, price, data, sort) values
  ('t_lv_star',  'title', '별지기',        0, '{"t":"별지기","st":"lvstar","tier":"gold","lv":5}'::jsonb, 900),
  ('d_lv_star',  'dice',  '별빛 주사위',   0, '{"bg":["#1c2b5e","#0a1230","#27407f"],"pip":"#f4f8ff","red":"#9fd0ff","fx":"starlight","tier":"legend","lv":10}'::jsonb, 901),
  ('cb_lv_star', 'cback', '별자리',        0, '{"a":"#16224a","b":"#060a1c","line":"#cfe0ff","pat":"constel","fx":"sparkle","tier":"legend","lv":15}'::jsonb, 902),
  ('cf_lv_star', 'cface', '별밤',          0, '{"bg":"#101a3a","ink":"#eef4ff","red":"#ff9ec4","fx":"starnight","tier":"legend","lv":25}'::jsonb, 903),
  ('bg_starsong', 'bgm',   '별의 노래',     0, '{"k":"starsong","tier":"legend","lv":30}'::jsonb, 904),
  ('n_lv_star',  'nick',  '별무리',        0, '{"fx":"stardust","tier":"legend","lv":35}'::jsonb, 905),
  ('th_starobs', 'theme', '별빛 천문대',   0, '{"k":"starobs","tier":"legend","lv":40}'::jsonb, 906),
  ('d_lv_nova',  'dice',  '초신성 주사위', 0, '{"bg":["#fff3c4","#ff7a3c","#b01c6e"],"pip":"#2a0a1e","red":"#fff8e0","fx":"nova","tier":"legend","lv":50}'::jsonb, 907),
  ('th_nova', 'theme', '초신성',        0, '{"k":"nova","tier":"legend","lv":50}'::jsonb, 908)
on conflict (id) do update set kind=excluded.kind, name=excluded.name, price=excluded.price, data=excluded.data, sort=excluded.sort;

-- 레벨 보상은 살 수 없다
create or replace function public.buy_item(item text) returns json
language plpgsql security definer set search_path to '' as $function$
declare u uuid := auth.uid(); pr int; bal int; lvl jsonb;
begin
  if u is null or not exists (select 1 from public.profiles where id = u) then raise exception 'login required'; end if;
  perform pg_advisory_xact_lock(hashtext(u::text));
  select price, data -> 'lv' into pr, lvl from public.items where id = item;
  if pr is null then raise exception 'no such item'; end if;
  if lvl is not null then raise exception 'level reward'; end if;
  if exists (select 1 from public.owned where user_id = u and item_id = item) then raise exception 'already owned'; end if;
  bal := (public._points(u) ->> 'balance')::int;
  if bal < pr then raise exception 'not enough points'; end if;
  insert into public.owned (user_id, item_id, paid) values (u, item, pr);
  return public._points(u);
end $function$;

-- 도달한 레벨의 보상을 받는다. 새로 받은 아이템 이름들을 돌려준다.
create or replace function public.claim_level_rewards() returns json
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); l int; got json;
begin
  if u is null or not exists (select 1 from public.profiles where id = u) then return '[]'::json; end if;
  l := public._level_of(public._xp(u));
  with ins as (
    insert into public.owned (user_id, item_id, paid)
    select u, i.id, 0 from public.items i where (i.data ->> 'lv') is not null and (i.data ->> 'lv')::int <= l
    on conflict do nothing returning item_id)
  select coalesce(json_agg(json_build_object('id', i.id, 'name', i.name, 'kind', i.kind, 'lv', (i.data ->> 'lv')::int) order by (i.data ->> 'lv')::int), '[]'::json)
    into got from ins join public.items i on i.id = ins.item_id;
  return got;
end $$;
revoke all on function public.claim_level_rewards() from public, anon;
grant execute on function public.claim_level_rewards() to authenticated;

select 'LVR1' as tag, (select count(*) from public.items where data ? 'lv') as n;
