-- CatFit: kết bạn, gửi quà giữa bạn bè, chỉ tài khoản thật được chia sẻ. Chạy được nhiều lần.

-- Tên đăng nhập công khai (@handle), lấy từ tài khoản thật, người dùng không tự đặt được.
alter table public.profiles add column if not exists handle text;
create unique index if not exists profiles_handle on public.profiles (handle);

create or replace function public.profiles_set_handle() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  select case when u.is_anonymous is not true and u.email like '%@catfit.app'
              then lower(split_part(u.email, '@', 1)) end
    into new.handle
    from auth.users u where u.id = new.user_id;
  return new;
end $$;
revoke execute on function public.profiles_set_handle() from public, anon, authenticated;
drop trigger if exists profiles_set_handle on public.profiles;
create trigger profiles_set_handle before insert or update on public.profiles
  for each row execute function public.profiles_set_handle();

-- Đã đăng ký tài khoản (không phải ẩn danh)?
create or replace function public.is_real() returns boolean
language sql stable set search_path = '' as $$
  select coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) = false
$$;

-- Chỉ tài khoản thật mới đăng bài, thả tim, ghim địa điểm.
drop policy if exists "posts: own insert" on public.posts;
create policy "posts: own insert" on public.posts for insert to authenticated
  with check (user_id = (select auth.uid()) and (select public.is_real()));
drop policy if exists "likes: own insert" on public.likes;
create policy "likes: own insert" on public.likes for insert to authenticated
  with check (user_id = (select auth.uid()) and (select public.is_real()));
drop policy if exists "places: own insert" on public.places;
create policy "places: own insert" on public.places for insert to authenticated
  with check (user_id = (select auth.uid()) and (select public.is_real()));

-- Bạn bè: một dòng cho mỗi lời mời; status = accepted là đã thành bạn.
create table if not exists public.friends (
  from_id    uuid not null default auth.uid() references public.profiles (user_id) on delete cascade,
  to_id      uuid not null references public.profiles (user_id) on delete cascade,
  status     text not null default 'pending' check (status in ('pending','accepted')),
  created_at timestamptz not null default now(),
  primary key (from_id, to_id),
  check (from_id <> to_id)
);
create index if not exists friends_to on public.friends (to_id);

create or replace function public.friends_before_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
declare rev text;
begin
  if (select handle from public.profiles where user_id = new.to_id) is null then
    raise exception 'Người này chưa có tài khoản';
  end if;
  if (select count(*) from public.friends
      where from_id = new.from_id and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'Gửi lời mời hơi nhanh, thử lại sau nhé';
  end if;
  select status into rev from public.friends where from_id = new.to_id and to_id = new.from_id;
  if rev is not null then
    -- người kia đã mời mình: đồng ý luôn, không tạo dòng mới
    update public.friends set status = 'accepted' where from_id = new.to_id and to_id = new.from_id;
    return null;
  end if;
  new.status := 'pending';
  new.created_at := now();
  return new;
end $$;
revoke execute on function public.friends_before_insert() from public, anon, authenticated;
drop trigger if exists friends_before_insert on public.friends;
create trigger friends_before_insert before insert on public.friends
  for each row execute function public.friends_before_insert();

alter table public.friends enable row level security;
drop policy if exists "friends: see own" on public.friends;
create policy "friends: see own" on public.friends for select to authenticated
  using ((select auth.uid()) in (from_id, to_id));
drop policy if exists "friends: send" on public.friends;
create policy "friends: send" on public.friends for insert to authenticated
  with check (from_id = (select auth.uid()) and (select public.is_real()));
drop policy if exists "friends: accept" on public.friends;
create policy "friends: accept" on public.friends for update to authenticated
  using (to_id = (select auth.uid())) with check (to_id = (select auth.uid()) and status = 'accepted');
drop policy if exists "friends: remove" on public.friends;
create policy "friends: remove" on public.friends for delete to authenticated
  using ((select auth.uid()) in (from_id, to_id));

revoke all on public.friends from anon, authenticated;
grant select, delete on public.friends to authenticated;
grant insert (to_id) on public.friends to authenticated;
grant update (status) on public.friends to authenticated;

-- Người đang đăng nhập có phải bạn của b không? (chỉ hỏi được về chính mình)
create or replace function public.is_friend(b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.friends
    where status = 'accepted' and ((from_id = (select auth.uid()) and to_id = b) or (from_id = b and to_id = (select auth.uid()))))
$$;
revoke execute on function public.is_friend(uuid) from public, anon;
grant execute on function public.is_friend(uuid) to authenticated;

-- Quà gửi cho bạn bè: tim, lời cổ vũ, cá. Người nhận đọc rồi xoá.
create table if not exists public.paws (
  id         bigint generated always as identity primary key,
  from_id    uuid not null default auth.uid() references public.profiles (user_id) on delete cascade,
  to_id      uuid not null references public.profiles (user_id) on delete cascade,
  kind       text not null check (kind in ('heart','cheer','gift')),
  i          smallint not null default 0 check (i between 0 and 9),
  created_at timestamptz not null default now()
);
create index if not exists paws_to on public.paws (to_id, created_at);

create or replace function public.paws_rate_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.paws
      where from_id = new.from_id and created_at > now() - interval '1 hour') >= 60 then
    raise exception 'Gửi hơi nhanh, thử lại sau nhé';
  end if;
  new.created_at := now();
  return new;
end $$;
revoke execute on function public.paws_rate_limit() from public, anon, authenticated;
drop trigger if exists paws_rate_limit on public.paws;
create trigger paws_rate_limit before insert on public.paws
  for each row execute function public.paws_rate_limit();

alter table public.paws enable row level security;
drop policy if exists "paws: see own" on public.paws;
create policy "paws: see own" on public.paws for select to authenticated
  using ((select auth.uid()) in (from_id, to_id));
drop policy if exists "paws: send to friend" on public.paws;
create policy "paws: send to friend" on public.paws for insert to authenticated
  with check (from_id = (select auth.uid()) and (select public.is_real()) and public.is_friend(to_id));
drop policy if exists "paws: receiver clears" on public.paws;
create policy "paws: receiver clears" on public.paws for delete to authenticated
  using (to_id = (select auth.uid()));

revoke all on public.paws from anon, authenticated;
grant select, delete on public.paws to authenticated;
grant insert (to_id, kind, i) on public.paws to authenticated;
