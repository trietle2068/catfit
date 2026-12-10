-- CatFit: địa điểm thú vị trên đường chạy. Chạy được nhiều lần.
create table if not exists public.places (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references public.profiles (user_id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 40),
  kind       text not null check (kind in ('food','drink','water','view','park','other')),
  note       text check (note is null or char_length(note) <= 140),
  lat        double precision not null check (lat between -90 and 90),
  lon        double precision not null check (lon between -180 and 180),
  created_at timestamptz not null default now()
);
create index if not exists places_latlon on public.places (lat, lon);

alter table public.posts add column if not exists place_id bigint references public.places on delete set null;
-- xoá ghim thì bài đăng kèm ghim cũng bị xoá
alter table public.posts drop constraint if exists posts_place_id_fkey;
alter table public.posts add constraint posts_place_id_fkey foreign key (place_id) references public.places on delete cascade;

create or replace function public.places_rate_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.places
      where user_id = new.user_id and created_at > now() - interval '1 hour') >= 20 then
    raise exception 'Ghim hơi nhanh, thử lại sau nhé';
  end if;
  new.created_at := now();
  return new;
end $$;
revoke execute on function public.places_rate_limit() from public, anon, authenticated;
drop trigger if exists places_rate_limit on public.places;
create trigger places_rate_limit before insert on public.places
  for each row execute function public.places_rate_limit();

alter table public.places enable row level security;
drop policy if exists "places: public read" on public.places;
create policy "places: public read" on public.places for select to anon, authenticated using (true);
drop policy if exists "places: own insert" on public.places;
create policy "places: own insert" on public.places for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "places: own delete" on public.places;
create policy "places: own delete" on public.places for delete to authenticated using (user_id = (select auth.uid()));

revoke all on public.places from anon, authenticated;
grant select on public.places to anon, authenticated;
grant insert (name, kind, note, lat, lon), delete on public.places to authenticated;
grant insert (body, km, min, place_id) on public.posts to authenticated;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'places') then
    alter publication supabase_realtime add table public.places;
  end if;
end $$;
