-- 닉네임 효과 8종 추가(2026-12-02): 가격이 높을수록 효과가 풍성하다. (Supabase SQL Editor에서 한 번 실행)
insert into public.items (id, kind, name, price, data, sort) values
  ('n_sunset',  'nick', '석양',       60,  '{"fx":"sunset"}'::jsonb,  30),
  ('n_ice',     'nick', '얼음 결정',  90,  '{"fx":"ice"}'::jsonb,     31),
  ('n_candy',   'nick', '캔디',       130, '{"fx":"candy"}'::jsonb,   32),
  ('n_toxic',   'nick', '맹독',       140, '{"fx":"toxic"}'::jsonb,   33),
  ('n_thunder', 'nick', '번개',       160, '{"fx":"thunder"}'::jsonb, 34),
  ('n_lava',    'nick', '용암',       320, '{"fx":"lava"}'::jsonb,    35),
  ('n_holo',    'nick', '홀로그램',   380, '{"fx":"holo"}'::jsonb,    36),
  ('n_royal',   'nick', '황금 왕관',  400, '{"fx":"royal"}'::jsonb,   37)
on conflict (id) do update set kind=excluded.kind, name=excluded.name, price=excluded.price, data=excluded.data, sort=excluded.sort;
select 'NK2' as tag, count(*) as n from public.items where kind='nick';
