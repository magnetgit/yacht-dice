-- 디자인 보강(2026-12-02): 그림을 크게 보강한 테마 4종을 전설 등급으로, 황금 뒷면은 용을 빼고 이름을 바꾼다. 가격은 그대로.
update public.items set data = data || '{"tier":"legend"}'::jsonb where id in ('th_autumn','th_winter','th_halloween','th_ocean');
update public.items set name = '황금 태양' where id = 'cb_dragon';
select 'DSN2' as tag, json_agg(json_build_object('id',id,'name',name,'tier',data->>'tier','price',price) order by id) as j from public.items where id in ('th_autumn','th_winter','th_halloween','th_ocean','cb_dragon');
