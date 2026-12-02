-- 원카드 카드 뒷면: 크리스마스를 선물 포장 디자인으로 바꾸고, 눈사람 뒷면을 새로 판다. (Supabase SQL Editor에서 한 번 실행)
update public.items set name = '크리스마스 선물 포장',
  data = '{"a":"#d42a35","b":"#8c111d","pat":"gift","line":"#f2c14e"}'::jsonb where id = 'cb_xmas';
insert into public.items (id, kind, name, price, data, sort) values
  ('cb_snowman', 'cback', '눈사람 친구', 150, '{"a":"#3a6fa8","b":"#132f57","pat":"snowman","line":"#dff1ff"}'::jsonb,
   (select coalesce(max(sort), 0) + 1 from public.items where kind = 'cback'))
on conflict (id) do update set name = excluded.name, price = excluded.price, data = excluded.data;
select 'BACKS ' || string_agg(id || ':' || name || ':' || (data->>'pat'), ' ') as r from public.items where id in ('cb_xmas','cb_snowman');
