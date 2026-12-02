-- 상점 새 종류: 사이트 테마(theme)와 BGM(bgm). 두 게임 공통으로 내 화면에만 적용된다. (Supabase SQL Editor에서 한 번 실행)
alter table public.items drop constraint if exists items_kind_check;
alter table public.items add constraint items_kind_check check (kind in ('nick', 'title', 'dice', 'felt', 'cback', 'cface', 'theme', 'bgm'));
alter table public.profiles add column if not exists eq_theme text references public.items (id) on delete set null;
alter table public.profiles add column if not exists eq_bgm text references public.items (id) on delete set null;

create or replace function public.equip_item(slot text, item text) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid();
begin
  if u is null then raise exception 'login required'; end if;
  if slot not in ('nick', 'title', 'dice', 'felt', 'cback', 'cface', 'theme', 'bgm') then raise exception 'bad slot'; end if;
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
  elsif slot = 'cface' then update public.profiles set eq_cface = item where id = u;
  elsif slot = 'theme' then update public.profiles set eq_theme = item where id = u;
  else update public.profiles set eq_bgm = item where id = u; end if;
end $$;

insert into public.items (id, kind, name, price, data, sort) values
  ('th_lavender', 'theme', '라벤더',             40,  '{"k":"lavender","tier":"common"}'::jsonb, 1),
  ('th_mint',     'theme', '민트',               40,  '{"k":"mint","tier":"common"}'::jsonb, 2),
  ('th_coral',    'theme', '코랄',               40,  '{"k":"coral","tier":"common"}'::jsonb, 3),
  ('th_midnight', 'theme', '미드나잇',           40,  '{"k":"midnight","tier":"common"}'::jsonb, 4),
  ('th_mocha',    'theme', '모카',               40,  '{"k":"mocha","tier":"common"}'::jsonb, 5),
  ('th_spring',   'theme', '봄 들판',            150, '{"k":"spring","tier":"epic"}'::jsonb, 10),
  ('th_summer',   'theme', '한여름 바다',        160, '{"k":"summer","tier":"epic"}'::jsonb, 11),
  ('th_autumn',   'theme', '가을 단풍',          150, '{"k":"autumn","tier":"epic"}'::jsonb, 12),
  ('th_winter',   'theme', '겨울 눈밤',          160, '{"k":"winter","tier":"epic"}'::jsonb, 13),
  ('th_halloween','theme', '할로윈 밤',          200, '{"k":"halloween","tier":"epic"}'::jsonb, 14),
  ('th_ocean',    'theme', '파도치는 바다',      200, '{"k":"ocean","tier":"epic"}'::jsonb, 15),
  ('th_cave',     'theme', '수정 동굴',          280, '{"k":"cave","tier":"legend"}'::jsonb, 20),
  ('th_casino',   'theme', '로열 카지노',        340, '{"k":"casino","tier":"legend"}'::jsonb, 21),
  ('th_deep',     'theme', '햇살 비치는 바닷속', 440, '{"k":"deep","tier":"legend"}'::jsonb, 22),
  ('th_sakura',   'theme', '벚꽃 바람',          500, '{"k":"sakura","tier":"legend"}'::jsonb, 23),
  ('th_resort',   'theme', '열대 휴양지',        650, '{"k":"resort","tier":"legend"}'::jsonb, 24),
  ('bg_bossa',    'bgm',   '해변의 보사노바',    60,  '{"k":"bossa"}'::jsonb, 1),
  ('bg_spring',   'bgm',   '봄날 오르골',        50,  '{"k":"spring"}'::jsonb, 2),
  ('bg_autumn',   'bgm',   '가을 기타',          50,  '{"k":"autumn"}'::jsonb, 3),
  ('bg_winter',   'bgm',   '겨울 종소리',        50,  '{"k":"winter"}'::jsonb, 4),
  ('bg_spooky',   'bgm',   '으스스한 왈츠',      60,  '{"k":"spooky"}'::jsonb, 5),
  ('bg_ocean',    'bgm',   '잔잔한 바다',        60,  '{"k":"ocean"}'::jsonb, 6),
  ('bg_cave',     'bgm',   '동굴의 울림',        60,  '{"k":"cave"}'::jsonb, 7),
  ('bg_casino',   'bgm',   '카지노 스윙',        80,  '{"k":"casino"}'::jsonb, 8),
  ('bg_sakura',   'bgm',   '벚꽃 가락',          80,  '{"k":"sakura"}'::jsonb, 9)
on conflict (id) do update set kind = excluded.kind, name = excluded.name, price = excluded.price, data = excluded.data, sort = excluded.sort;
update public.items set data = data || '{"tier":"rare"}'::jsonb where id = 'd_ink';

select 'THEMES ' || (select count(*) from public.items where kind in ('theme','bgm')) as r;
