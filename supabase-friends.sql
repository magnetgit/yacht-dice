-- 친구: 요청 → 수락하면 양쪽에 친구 행이 생긴다. 메모(10자)는 적은 사람만 볼 수 있다. (Supabase SQL Editor에서 한 번 실행)
-- 접속 상태는 DB가 아니라 라운지 실시간 채널(presence)로 본다.
create table if not exists public.friend_requests (
  from_id uuid not null references public.profiles(id) on delete cascade,
  to_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (from_id, to_id),
  check (from_id <> to_id)
);
create index if not exists friend_requests_to_idx on public.friend_requests (to_id);
alter table public.friend_requests enable row level security;
drop policy if exists "my requests" on public.friend_requests;
create policy "my requests" on public.friend_requests for select to authenticated
  using (from_id = (select auth.uid()) or to_id = (select auth.uid()));
revoke all on public.friend_requests from anon, authenticated;
grant select on public.friend_requests to authenticated;

create table if not exists public.friends (
  user_id uuid not null references public.profiles(id) on delete cascade,
  friend_id uuid not null references public.profiles(id) on delete cascade,
  memo text not null default '' check (length(memo) <= 10),
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id),
  check (user_id <> friend_id)
);
create index if not exists friends_friend_idx on public.friends (friend_id);
alter table public.friends enable row level security;
drop policy if exists "my friends" on public.friends;
create policy "my friends" on public.friends for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.friends from anon, authenticated;
grant select on public.friends to authenticated;

-- 요청 보내기. 상대가 이미 나에게 요청했으면 바로 친구가 된다. 돌려주는 값: 'sent' | 'friends' | 'already'
create or replace function public.friend_request(target uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid();
begin
  if u is null or target is null or u = target or not exists (select 1 from public.profiles where id = target) then raise exception 'bad target'; end if;
  if public.is_banned_now() then raise exception 'banned'; end if;
  if exists (select 1 from public.friends where user_id = u and friend_id = target) then return 'already'; end if;
  if exists (select 1 from public.friend_requests where from_id = target and to_id = u) then
    delete from public.friend_requests where (from_id = target and to_id = u) or (from_id = u and to_id = target);
    insert into public.friends (user_id, friend_id) values (u, target), (target, u) on conflict do nothing;
    return 'friends';
  end if;
  if (select count(*) from public.friend_requests where from_id = u and created_at > now() - interval '1 hour') >= 30 then raise exception 'too many'; end if;
  if (select count(*) from public.friends where user_id = u) >= 200 then raise exception 'full'; end if;
  insert into public.friend_requests (from_id, to_id) values (u, target) on conflict do nothing;
  return 'sent';
end $$;

-- 받은 요청에 답하기 (수락/거절). 보낸 요청 취소도 여기로 (from = 나 자신이 아니라 상대 id를 넣으면 받은 요청)
create or replace function public.friend_respond(other uuid, accept boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid();
begin
  if u is null then raise exception 'login required'; end if;
  if not exists (select 1 from public.friend_requests where from_id = other and to_id = u) then return 'none'; end if;
  delete from public.friend_requests where (from_id = other and to_id = u) or (from_id = u and to_id = other);
  if accept then
    if (select count(*) from public.friends where user_id = u) >= 200 then raise exception 'full'; end if;
    insert into public.friends (user_id, friend_id) values (u, other), (other, u) on conflict do nothing;
    return 'friends';
  end if;
  return 'declined';
end $$;

create or replace function public.friend_cancel(other uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.friend_requests where from_id = auth.uid() and to_id = other;
$$;

create or replace function public.friend_remove(other uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.friends where (user_id = auth.uid() and friend_id = other) or (user_id = other and friend_id = auth.uid());
$$;

create or replace function public.friend_memo(other uuid, m text) returns void
language sql security definer set search_path = '' as $$
  update public.friends set memo = left(coalesce(trim(m), ''), 10) where user_id = auth.uid() and friend_id = other;
$$;

-- 친구 목록과 받은/보낸 요청을 한 번에 (이름·닉네임 포함)
create or replace function public.friend_list() returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'friends', coalesce((select json_agg(json_build_object('id', p.id, 'name', coalesce(p.nick, p.username), 'memo', f.memo) order by coalesce(p.nick, p.username))
                from public.friends f join public.profiles p on p.id = f.friend_id where f.user_id = auth.uid()), '[]'::json),
    'incoming', coalesce((select json_agg(json_build_object('id', p.id, 'name', coalesce(p.nick, p.username), 'at', r.created_at) order by r.created_at desc)
                from public.friend_requests r join public.profiles p on p.id = r.from_id where r.to_id = auth.uid()), '[]'::json),
    'outgoing', coalesce((select json_agg(r.to_id) from public.friend_requests r where r.from_id = auth.uid()), '[]'::json))
$$;

revoke all on function public.friend_request(uuid), public.friend_respond(uuid, boolean), public.friend_cancel(uuid),
  public.friend_remove(uuid), public.friend_memo(uuid, text), public.friend_list() from public, anon;
grant execute on function public.friend_request(uuid), public.friend_respond(uuid, boolean), public.friend_cancel(uuid),
  public.friend_remove(uuid), public.friend_memo(uuid, text), public.friend_list() to authenticated;

select 'FRIENDS ok' as r;
