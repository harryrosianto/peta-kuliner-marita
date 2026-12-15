-- Peta Kuliner: skema database + aturan keamanan (Row Level Security) untuk Supabase.
-- Jalankan sekali di Supabase: SQL Editor → New query → tempel seluruh file ini → Run.
-- Aman dijalankan ulang (memakai IF NOT EXISTS / DROP ... IF EXISTS).

-- ========== Tabel ==========

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  created_at timestamptz not null default now()
);

create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

create table if not exists public.places (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  status text not null default 'done' check (status in ('done','wish')),
  cat text not null default 'lain' check (cat in ('sunda','betawi','padang','chinese','sate','soto','kopi','jajanan','manis','seafood','jepang','comfort','lain')),
  area text not null default '' check (char_length(area) <= 160),
  gmaps text not null default '' check (gmaps = '' or (gmaps ~ '^https://' and char_length(gmaps) <= 2000)),
  lat double precision not null,
  lng double precision not null,
  city text not null check (city in ('jakarta','bandung')),
  loc_src text not null default 'map' check (loc_src in ('map','link','gps')),
  visit_date date,
  rating smallint not null default 0 check (rating between 0 and 5),
  price smallint not null default 0 check (price between 0 and 5),
  again text not null default '' check (again in ('','wajib','boleh','cukup')),
  dishes text not null default '' check (char_length(dishes) <= 1500),
  notes text not null default '' check (char_length(notes) <= 4000),
  tips text not null default '' check (char_length(tips) <= 300),
  photos jsonb not null default '[]'::jsonb check (jsonb_typeof(photos) = 'array' and jsonb_array_length(photos) <= 15),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- titik harus berada di dalam peta Jakarta atau Bandung
  check (
    (city = 'jakarta' and lat between -6.38 and -6.05 and lng between 106.66 and 106.99) or
    (city = 'bandung' and lat between -6.98 and -6.78 and lng between 107.52 and 107.71)
  )
);
-- Kolom tambahan: jam buka, rute transum (langkah demi langkah), dan checklist zero waste.
-- Ditulis sebagai ALTER supaya aman dijalankan ulang di proyek yang sudah ada.
alter table public.places add column if not exists hours text not null default '' check (char_length(hours) <= 120);
alter table public.places add column if not exists transit jsonb not null default '[]'::jsonb
  check (jsonb_typeof(transit) = 'array' and jsonb_array_length(transit) <= 8 and octet_length(transit::text) <= 4000);
alter table public.places add column if not exists eco jsonb not null default '{}'::jsonb
  check (jsonb_typeof(eco) = 'object' and octet_length(eco::text) <= 600);

-- Daftar kategori yang boleh dipakai. Ditulis ulang di sini supaya proyek lama ikut mendapat kategori baru.
alter table public.places drop constraint if exists places_cat_check;
alter table public.places add constraint places_cat_check
  check (cat in ('sunda','betawi','padang','chinese','sate','soto','kopi','jajanan','manis','seafood','jepang','comfort','lain'));

-- Sumber titik lokasi: ketuk di peta, link Google Maps, atau GPS HP.
alter table public.places drop constraint if exists places_loc_src_check;
alter table public.places add constraint places_loc_src_check check (loc_src in ('map','link','gps'));

create index if not exists places_user_idx on public.places(user_id);
create index if not exists places_created_idx on public.places(created_at);

create table if not exists public.reports (
  id bigint generated always as identity primary key,
  place_id uuid not null references public.places(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reason text not null check (char_length(reason) between 1 and 300),
  created_at timestamptz not null default now(),
  unique (place_id, user_id)
);

-- ========== Fungsi bantu ==========

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- Pemilik dan waktu dibuat tidak bisa diubah lewat update; updated_at diisi otomatis.
create or replace function public.places_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.user_id := auth.uid();
    new.created_at := now();
    -- batas spam: maksimal 30 tempat baru per orang per 24 jam
    if (select count(*) from public.places where user_id = auth.uid() and created_at > now() - interval '24 hours') >= 30 then
      raise exception 'Batas harian tercapai: maksimal 30 tempat baru per hari. Coba lagi besok.';
    end if;
  else
    new.user_id := old.user_id;
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists places_guard on public.places;
create trigger places_guard before insert or update on public.places
for each row execute function public.places_guard();

-- ========== Row Level Security ==========

alter table public.profiles enable row level security;
alter table public.admins   enable row level security;
alter table public.places   enable row level security;
alter table public.reports  enable row level security;

-- profiles: semua orang boleh membaca nama; tiap orang hanya mengatur namanya sendiri
drop policy if exists "profiles read"   on public.profiles;
drop policy if exists "profiles insert" on public.profiles;
drop policy if exists "profiles update" on public.profiles;
create policy "profiles read"   on public.profiles for select using (true);
create policy "profiles insert" on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "profiles update" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- admins: hanya bisa melihat baris dirinya sendiri; menambah admin hanya lewat dashboard/SQL
drop policy if exists "admins self" on public.admins;
create policy "admins self" on public.admins for select to authenticated using (user_id = auth.uid());

-- places: publik boleh membaca; yang login boleh menambah; hanya pemilik (atau admin) boleh mengubah/menghapus
drop policy if exists "places read"   on public.places;
drop policy if exists "places insert" on public.places;
drop policy if exists "places update" on public.places;
drop policy if exists "places delete" on public.places;
create policy "places read"   on public.places for select using (true);
create policy "places insert" on public.places for insert to authenticated with check (user_id = auth.uid());
create policy "places update" on public.places for update to authenticated
  using (user_id = auth.uid() or public.is_admin()) with check (user_id = auth.uid() or public.is_admin());
create policy "places delete" on public.places for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- reports: yang login boleh melapor; hanya admin yang bisa membaca/menghapus laporan
drop policy if exists "reports insert" on public.reports;
drop policy if exists "reports admin read" on public.reports;
drop policy if exists "reports admin delete" on public.reports;
create policy "reports insert" on public.reports for insert to authenticated with check (user_id = auth.uid());
create policy "reports admin read" on public.reports for select to authenticated using (public.is_admin());
create policy "reports admin delete" on public.reports for delete to authenticated using (public.is_admin());

-- hak dasar (RLS di atas tetap membatasi baris mana yang boleh)
grant select on public.places, public.profiles to anon, authenticated;
grant insert, update, delete on public.places to authenticated;
grant insert, update on public.profiles to authenticated;
grant select on public.admins to authenticated;
grant insert, select, delete on public.reports to authenticated;

-- ========== Penyimpanan foto ==========
-- Bucket publik (foto bisa dilihat siapa saja), maks. 5 MB per file, hanya JPG/PNG/WebP.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "photos read"   on storage.objects;
drop policy if exists "photos upload" on storage.objects;
drop policy if exists "photos delete" on storage.objects;
create policy "photos read" on storage.objects for select using (bucket_id = 'photos');
-- tiap orang hanya boleh mengunggah ke foldernya sendiri: <user_id>/<nama-file>
create policy "photos upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "photos delete" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- ========== Realtime ==========
-- supaya peta di browser orang lain ikut ter-update saat ada tempat baru
do $$ begin
  alter publication supabase_realtime add table public.places;
exception when duplicate_object then null; end $$;
