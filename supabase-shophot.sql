-- 상점 인기 상품: 최근 30일 동안 많이 팔린 아이템 (종류마다 위에서 3개, 2번 이상 팔린 것만). 누가 샀는지는 내보내지 않는다.
create or replace function public.shop_hot() returns json
language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(json_build_object('id', id, 'n', n)), '[]'::json) from (
    select id, n, row_number() over (partition by kind order by n desc, id) rk from (
      select i.id, i.kind, count(*)::int n from public.owned o join public.items i on i.id = o.item_id
      where o.bought_at > now() - interval '30 days' group by i.id, i.kind) x
    where n >= 2) y where rk <= 3
$$;
revoke all on function public.shop_hot() from public;
grant execute on function public.shop_hot() to anon, authenticated;
select 'HOT ' || public.shop_hot()::text as r;
