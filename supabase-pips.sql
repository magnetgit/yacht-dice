-- 주사위 눈 가독성: 눈과 바탕의 색 대비가 낮던 주사위 색 조정 (Supabase SQL Editor에서 한 번 실행)
update public.items set data = data::jsonb || '{"bg":["#1f74ba","#0d4180"],"pip":"#ffffff","red":"#ffe06a"}'::jsonb where id = 'd_ocean';
update public.items set data = data::jsonb || '{"bg":["#14804f","#0a6139","#063d25"],"pip":"#ffffff","red":"#ffe08a"}'::jsonb where id = 'd_emerald';
update public.items set data = data::jsonb || '{"bg":["#3567d6","#1a3fa8","#0c2a78"],"pip":"#ffffff","red":"#ffd36a"}'::jsonb where id = 'd_sapphire';
update public.items set data = data::jsonb || '{"bg":["#fff0b3","#ecc457","#d29c2e"],"pip":"#2a1c02","red":"#6e140c"}'::jsonb where id = 'd_gold';
update public.items set data = data::jsonb || '{"pip":"#17423a","red":"#a8281f"}'::jsonb where id = 'd_mint';
update public.items set data = data::jsonb || '{"pip":"#7a2848","red":"#b8124f"}'::jsonb where id = 'd_sakura';
update public.items set data = data::jsonb || '{"red":"#8a6012"}'::jsonb where id = 'd_marble';
update public.items set data = data::jsonb || '{"pip":"#4a3d55","red":"#a83563"}'::jsonb where id = 'd_pearl';
update public.items set data = data::jsonb || '{"bg":["#d03a33","#9e2420"]}'::jsonb where id = 'd_ruby';
select 'DICE '||string_agg(id||'='||(data::jsonb->>'pip')||'/'||(data::jsonb->'bg'->>0), ', ' order by id) from public.items where kind = 'dice';
