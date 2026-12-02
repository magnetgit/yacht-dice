-- 새 테마 '태엽 공방'(스팀펑크, 2026-12-02): 상점 아이템 등록. (Supabase SQL Editor에서 한 번 실행)
insert into public.items (id, kind, name, price, data, sort) values
  ('th_steam', 'theme', '태엽 공방', 520, '{"k":"steam","tier":"legend"}'::jsonb, 25)
on conflict (id) do update set kind=excluded.kind, name=excluded.name, price=excluded.price, data=excluded.data, sort=excluded.sort;
select 'STM1' as tag, json_agg(json_build_object('id',id,'name',name,'price',price,'tier',data->>'tier') order by sort) as j from public.items where kind='theme' and sort>=20;
