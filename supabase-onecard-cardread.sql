-- 원카드 카드 앞면 가독성: 크래프트지·골드 포일은 빨간 무늬(♥♦)와 검은 무늬(♠♣)가 둘 다 어두운 갈색이라 구별이 어려웠다.
-- 검정은 더 검게, 빨강은 더 선명하게 (빨강-검정 대비 2.0/1.8 → 3.2/3.1). 이미 산 사람에게도 바로 적용된다. (Supabase SQL Editor에서 한 번 실행)
update public.items set data = data || '{"ink":"#1c140a","red":"#c42a1c"}'::jsonb where id = 'cf_kraft';
update public.items set data = data || '{"ink":"#1c1404","red":"#c0241a"}'::jsonb where id = 'cf_gold';
select 'CFACE ' || string_agg(id || '=' || (data->>'ink') || '/' || (data->>'red'), ' ') as r from public.items where id in ('cf_kraft','cf_gold');
