-- 채팅 읽어 주기: 내 목소리 (요트 다이스·원카드 공통, Supabase SQL Editor에서 한 번 실행)
alter table public.profiles add column if not exists tts_voice text check (tts_voice ~ '^[a-z]{2,12}$');
create or replace function public.set_tts_voice(v text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'login required'; end if;
  if v is not null and v !~ '^[a-z]{2,12}$' then raise exception 'bad voice'; end if;
  update public.profiles set tts_voice = v where id = auth.uid();
end $$;
revoke execute on function public.set_tts_voice(text) from public, anon;
grant execute on function public.set_tts_voice(text) to authenticated;
