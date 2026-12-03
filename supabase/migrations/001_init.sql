-- glutensiz tarayıcı: ilk şema
-- supabase dashboard > sql editor'a yapıştırıp çalıştırın

create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create table if not exists public.products (
  barcode text primary key check (char_length(barcode) between 4 and 32),
  name text not null check (char_length(name) <= 200),
  brand text check (char_length(brand) <= 120),
  ingredients_text text not null check (char_length(ingredients_text) <= 8000),
  traces_text text check (char_length(traces_text) <= 2000),
  gluten_free_claim boolean not null default false,
  verified_by text,
  verified_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.submissions (
  id uuid primary key default gen_random_uuid(),
  barcode text not null check (char_length(barcode) between 4 and 32),
  kind text not null check (kind in ('missing', 'correction')),
  product_name text check (char_length(product_name) <= 200),
  note text check (char_length(note) <= 1000),
  ocr_text text check (char_length(ocr_text) <= 8000),
  front_photo_path text,
  ingredients_photo_path text not null,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  reviewer text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists submissions_status_idx
  on public.submissions (status, created_at desc);

alter table public.admins enable row level security;
alter table public.products enable row level security;
alter table public.submissions enable row level security;

-- herkes doğrulanmış ürünleri okuyabilir, sadece yöneticiler yazar
drop policy if exists "products read" on public.products;
create policy "products read" on public.products
  for select to anon, authenticated using (true);

drop policy if exists "products admin write" on public.products;
create policy "products admin write" on public.products
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- herkes bildirim gönderebilir, sadece yöneticiler görür ve günceller
drop policy if exists "submissions insert" on public.submissions;
create policy "submissions insert" on public.submissions
  for insert to anon, authenticated
  with check (status = 'pending' and reviewer is null and reviewed_at is null);

drop policy if exists "submissions admin read" on public.submissions;
create policy "submissions admin read" on public.submissions
  for select to authenticated using (public.is_admin());

drop policy if exists "submissions admin update" on public.submissions;
create policy "submissions admin update" on public.submissions
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "admins self read" on public.admins;
create policy "admins self read" on public.admins
  for select to authenticated using (user_id = auth.uid());

-- bildirim fotoğrafları: gizli bucket
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('submissions', 'submissions', false, 5242880, array['image/jpeg'])
on conflict (id) do nothing;

drop policy if exists "submission photos upload" on storage.objects;
create policy "submission photos upload" on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'submissions');

drop policy if exists "submission photos admin read" on storage.objects;
create policy "submission photos admin read" on storage.objects
  for select to authenticated
  using (bucket_id = 'submissions' and public.is_admin());

-- yönetici eklemek için (authentication > users'tan kullanıcıyı oluşturduktan sonra):
-- insert into public.admins (user_id)
--   select id from auth.users where email = 'yonetici@ornek.com';
