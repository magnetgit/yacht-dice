-- 진단 기록: 게임 도중 다른 게임으로 바뀌는 문제(점수표가 모두 비는 현상)가 생기면 화면이 최근 테이블 기록을 한 번 보낸다.
-- 아무도 읽을 수 없고(관리자는 SQL Editor로만 확인), 넣기는 diag_put()으로만. 30일 지난 것은 지운다. (Supabase SQL Editor에서 한 번 실행)
create table if not exists public.diag (
  id bigserial primary key,
  at timestamptz not null default now(),
  uid uuid,
  why text not null,
  d jsonb not null
);
alter table public.diag enable row level security;
revoke all on public.diag from anon, authenticated;

create or replace function public.diag_put(w text, d jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if w is null or length(w) > 40 or d is null or pg_column_size(d) > 16000 then return; end if;
  if (select count(*) from public.diag where at > now() - interval '1 minute') >= 30 then return; end if;
  delete from public.diag where at < now() - interval '30 days';
  insert into public.diag (uid, why, d) values (auth.uid(), w, d);
end $$;
revoke all on function public.diag_put(text, jsonb) from public;
grant execute on function public.diag_put(text, jsonb) to anon, authenticated;

select 'DIAG ok' as r, (select count(*) from public.diag) as n;
