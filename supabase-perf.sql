-- DB 최적화 (Supabase SQL Editor에서 한 번 실행). 규칙의 뜻은 바뀌지 않는다.
-- 1) 보안 규칙(RLS)의 auth.uid()를 (select auth.uid())로 감싼다.
--    그냥 쓰면 행마다 다시 계산하고, 감싸면 쿼리마다 한 번만 계산한다.
do $$
declare p record; q text; c text; sql text;
begin
  for p in select tablename, policyname, qual, with_check from pg_policies
           where schemaname = 'public'
             and (coalesce(qual,'') || coalesce(with_check,'')) like '%auth.uid()%'
             and (coalesce(qual,'') || coalesce(with_check,'')) not ilike '%select auth.uid()%'
  loop
    q := replace(p.qual, 'auth.uid()', '(select auth.uid())');
    c := replace(p.with_check, 'auth.uid()', '(select auth.uid())');
    sql := format('alter policy %I on public.%I', p.policyname, p.tablename);
    if q is not null then sql := sql || ' using (' || q || ')'; end if;
    if c is not null then sql := sql || ' with check (' || c || ')'; end if;
    execute sql;
  end loop;
end $$;

-- 2) 외래 키에 색인이 없으면 만든다 (지우거나 바꿀 때 전체를 훑지 않게).
do $$
declare f record;
begin
  for f in
    select c.conrelid::regclass as tbl, c.conname, a.attname as col
    from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
    where c.contype = 'f' and c.connamespace = 'public'::regnamespace and array_length(c.conkey,1) = 1
      and not exists (select 1 from pg_index i where i.indrelid = c.conrelid and i.indkey[0] = c.conkey[1])
  loop
    execute format('create index if not exists %I on %s (%I)', left('ix_' || f.conname, 63), f.tbl, f.col);
  end loop;
end $$;

-- 확인: 둘 다 0이면 끝
select
  (select count(*) from pg_policies where schemaname='public'
     and (coalesce(qual,'')||coalesce(with_check,'')) like '%auth.uid()%'
     and (coalesce(qual,'')||coalesce(with_check,'')) not ilike '%select auth.uid()%') as slow_policies_left,
  (select count(*) from pg_constraint c where c.contype='f' and c.connamespace='public'::regnamespace and array_length(c.conkey,1)=1
     and not exists (select 1 from pg_index i where i.indrelid=c.conrelid and i.indkey[0]=c.conkey[1])) as unindexed_fk_left;
