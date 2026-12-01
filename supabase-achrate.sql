-- 업적 달성률: 업적마다 전체 유저(가입한 계정) 중 몇 %가 달성했는지 (Supabase SQL Editor에서 한 번 실행)
-- 누가 달성했는지는 알려주지 않고, 업적별 비율만 돌려준다.
create or replace function public.ach_rates(g text) returns json
language sql stable security definer set search_path = '' as $$
  with n as (select greatest(count(*), 1)::numeric c from public.profiles),
       k as (select ach_id, count(*) k from public.user_achievements group by ach_id)
  select coalesce(json_object_agg(a.id, round(100 * coalesce(k.k, 0) / n.c, 1)), '{}'::json)
  from public.achievements a cross join n left join k on k.ach_id = a.id
  where a.game = g
$$;
revoke all on function public.ach_rates(text) from public;
grant execute on function public.ach_rates(text) to anon, authenticated;

select public.ach_rates('yacht') as yacht, public.ach_rates('onecard') as onecard;
