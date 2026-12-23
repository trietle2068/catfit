-- CatFit: lưu mèo, hồ sơ công khai, bảng tin cộng đồng.
-- Chạy được nhiều lần (idempotent).

create table if not exists public.cats (
  user_id    uuid primary key default auth.uid() references auth.users on delete cascade,
  state      jsonb not null check (jsonb_typeof(state) = 'object' and pg_column_size(state) < 1000000),
  updated_at timestamptz not null default now()
);

create table if not exists public.profiles (
  user_id     uuid primary key default auth.uid() references auth.users on delete cascade,
  name        text not null check (char_length(name) between 1 and 14),
  coat        text not null check (coat in ('orange','black','grey','cream','calico','siam','white')),
  wear        jsonb not null default '{}' check (jsonb_typeof(wear) = 'object' and pg_column_size(wear) < 600),
  steps_today integer not null default 0 check (steps_today between 0 and 200000),
  day         text not null default '' check (char_length(day) <= 10),
  total_km    numeric(8,2) not null default 0 check (total_km between 0 and 100000),
  updated_at  timestamptz not null default now()
);
create index if not exists profiles_day_steps on public.profiles (day, steps_today desc);

create table if not exists public.posts (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references public.profiles (user_id) on delete cascade,
  body       text not null check (char_length(body) between 1 and 140),
  km         numeric(5,2) check (km is null or km between 0 and 100),
  min        integer check (min is null or min between 0 and 600),
  created_at timestamptz not null default now()
);
create index if not exists posts_created on public.posts (created_at desc);

create table if not exists public.likes (
  post_id bigint not null references public.posts on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  primary key (post_id, user_id)
);

-- Chống spam: tối đa 10 bài mỗi giờ cho mỗi người.
create or replace function public.posts_rate_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.posts
      where user_id = new.user_id and created_at > now() - interval '1 hour') >= 10 then
    raise exception 'Đăng quá nhanh, thử lại sau nhé';
  end if;
  new.created_at := now();
  return new;
end $$;
drop trigger if exists posts_rate_limit on public.posts;
create trigger posts_rate_limit before insert on public.posts
  for each row execute function public.posts_rate_limit();

create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists cats_touch on public.cats;
create trigger cats_touch before insert or update on public.cats for each row execute function public.touch_updated_at();
drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch before insert or update on public.profiles for each row execute function public.touch_updated_at();

-- Row Level Security
alter table public.cats     enable row level security;
alter table public.profiles enable row level security;
alter table public.posts    enable row level security;
alter table public.likes    enable row level security;

drop policy if exists "cats: own" on public.cats;
create policy "cats: own" on public.cats for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy if exists "profiles: public read" on public.profiles;
create policy "profiles: public read" on public.profiles for select to anon, authenticated using (true);
drop policy if exists "profiles: own insert" on public.profiles;
create policy "profiles: own insert" on public.profiles for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "profiles: own update" on public.profiles;
create policy "profiles: own update" on public.profiles for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy if exists "posts: public read" on public.posts;
create policy "posts: public read" on public.posts for select to anon, authenticated using (true);
drop policy if exists "posts: own insert" on public.posts;
create policy "posts: own insert" on public.posts for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "posts: own delete" on public.posts;
create policy "posts: own delete" on public.posts for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "likes: public read" on public.likes;
create policy "likes: public read" on public.likes for select to anon, authenticated using (true);
drop policy if exists "likes: own insert" on public.likes;
create policy "likes: own insert" on public.likes for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "likes: own delete" on public.likes;
create policy "likes: own delete" on public.likes for delete to authenticated using (user_id = (select auth.uid()));

-- Quyền cho Data API
revoke all on public.cats, public.profiles, public.posts, public.likes from anon, authenticated;
grant select, insert, update on public.cats to authenticated;
grant select on public.profiles, public.posts, public.likes to anon, authenticated;
grant insert, update on public.profiles to authenticated;
grant insert (body, km, min), delete on public.posts to authenticated;
grant insert, delete on public.likes to authenticated;

-- Bảng tin cập nhật trực tiếp
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'posts') then
    alter publication supabase_realtime add table public.posts;
  end if;
end $$;

-- Hàm trigger không được gọi trực tiếp qua API
revoke execute on function public.posts_rate_limit() from public, anon, authenticated;
revoke execute on function public.touch_updated_at() from public, anon, authenticated;

-- ---------- quà bước chạy do admin phát ----------
-- Thêm quà: chạy trong Supabase SQL editor (người dùng không tự thêm được), ví dụ:
--   insert into public.grants (to_id, steps, note)
--   select id, 20000, 'Quà Noel' from auth.users where email = 'tendangnhap@catfit.app';
-- App tự nhận quà lần mở tới: xoá dòng trên máy chủ rồi mới cộng vào ví, nên không bị cộng hai lần.
create table if not exists public.grants (
  id         bigint generated always as identity primary key,
  to_id      uuid not null references public.profiles (user_id) on delete cascade,
  steps      integer not null check (steps between 1 and 1000000),
  note       text not null default '' check (char_length(note) <= 80),
  created_at timestamptz not null default now()
);
create index if not exists grants_to on public.grants (to_id);
alter table public.grants enable row level security;
drop policy if exists "grants: see own" on public.grants;
create policy "grants: see own" on public.grants for select to authenticated using (to_id = (select auth.uid()));
drop policy if exists "grants: receiver claims" on public.grants;
create policy "grants: receiver claims" on public.grants for delete to authenticated using (to_id = (select auth.uid()));
revoke all on public.grants from anon, authenticated;
grant select, delete on public.grants to authenticated;
