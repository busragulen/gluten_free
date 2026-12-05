-- glutensiz tarayıcı: mekân haritası ve kullanıcı değerlendirmeleri
-- 002_hardening.sql'den sonra sql editor'da çalıştırın.
-- ön koşul: anonim oturum açık olmalı (002 ile aynı).
-- herkes okuyabilir (rpc ile), oturumlu kullanıcı mekân ve değerlendirme ekler.
-- yönetici uygunsuz kaydı hidden = true yaparak gizler.

create table if not exists public.places (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 2 and 120),
  category text not null default 'restaurant'
    check (category in ('restaurant', 'cafe', 'bakery', 'market', 'other')),
  city text check (char_length(city) <= 60),
  address text check (char_length(address) <= 300),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists places_lat_lng_idx
  on public.places (lat, lng) where not hidden;

create table if not exists public.place_reviews (
  id uuid primary key default gen_random_uuid(),
  place_id uuid not null references public.places (id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  separate_fryer text not null default 'unknown'
    check (separate_fryer in ('yes', 'no', 'unknown')),
  separate_prep text not null default 'unknown'
    check (separate_prep in ('yes', 'no', 'unknown')),
  staff_aware text not null default 'unknown'
    check (staff_aware in ('yes', 'no', 'unknown')),
  gf_menu text not null default 'unknown'
    check (gf_menu in ('yes', 'no', 'unknown')),
  got_sick boolean not null default false,
  comment text check (char_length(comment) <= 1000),
  visited_on date,
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (place_id, user_id)
);

create index if not exists place_reviews_place_idx
  on public.place_reviews (place_id) where not hidden;

alter table public.places enable row level security;
alter table public.place_reviews enable row level security;

-- tablolar doğrudan yalnızca kendi kaydını görür; herkese açık okuma rpc ile
drop policy if exists "places own read" on public.places;
create policy "places own read" on public.places
  for select to authenticated
  using (created_by = auth.uid() or public.is_admin());

drop policy if exists "places insert" on public.places;
create policy "places insert" on public.places
  for insert to authenticated
  with check (created_by = auth.uid() and hidden = false);

drop policy if exists "places admin write" on public.places;
create policy "places admin write" on public.places
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "places admin delete" on public.places;
create policy "places admin delete" on public.places
  for delete to authenticated using (public.is_admin());

drop policy if exists "reviews own read" on public.place_reviews;
create policy "reviews own read" on public.place_reviews
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists "reviews insert" on public.place_reviews;
create policy "reviews insert" on public.place_reviews
  for insert to authenticated
  with check (user_id = auth.uid() and hidden = false);

drop policy if exists "reviews own update" on public.place_reviews;
create policy "reviews own update" on public.place_reviews
  for update to authenticated
  using (user_id = auth.uid() or public.is_admin())
  with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "reviews own delete" on public.place_reviews;
create policy "reviews own delete" on public.place_reviews
  for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- mekân ekleme: kullanıcı başına günde 5, yakında aynı adla mükerrer kayıt yok
create or replace function public.enforce_place_limits()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'oturum gerekli' using errcode = '42501';
  end if;
  new.created_by := v_uid;
  new.hidden := false;
  new.name := btrim(new.name);

  if exists (
    select 1 from public.places p
    where not p.hidden
      and lower(p.name) = lower(new.name)
      and abs(p.lat - new.lat) < 0.001
      and abs(p.lng - new.lng) < 0.001
  ) then
    raise exception 'mekân zaten kayıtlı'
      using errcode = 'P0001', hint = 'duplicate';
  end if;

  if public.is_admin() then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtext('place:' || v_uid::text));
  if (select count(*) from public.places
        where created_by = v_uid
          and created_at > now() - interval '1 day') >= 5 then
    raise exception 'çok fazla mekân eklendi'
      using errcode = 'P0001', hint = 'rate_limited';
  end if;
  return new;
end;
$$;

drop trigger if exists places_limits on public.places;
create trigger places_limits
  before insert on public.places
  for each row execute function public.enforce_place_limits();

-- değerlendirme: kullanıcı başına günde 20; kullanıcı gizlenmiş kaydı açamaz
create or replace function public.enforce_review_rules()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'oturum gerekli' using errcode = '42501';
  end if;

  if tg_op = 'UPDATE' then
    new.updated_at := now();
    if not public.is_admin() then
      new.user_id := old.user_id;
      new.place_id := old.place_id;
      new.hidden := old.hidden;
      new.created_at := old.created_at;
    end if;
    return new;
  end if;

  new.user_id := v_uid;
  new.hidden := false;
  if public.is_admin() then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtext('review:' || v_uid::text));
  if (select count(*) from public.place_reviews
        where user_id = v_uid
          and created_at > now() - interval '1 day') >= 20 then
    raise exception 'çok fazla değerlendirme gönderildi'
      using errcode = 'P0001', hint = 'rate_limited';
  end if;
  return new;
end;
$$;

drop trigger if exists place_reviews_rules on public.place_reviews;
create trigger place_reviews_rules
  before insert or update on public.place_reviews
  for each row execute function public.enforce_review_rules();

-- haritadaki görünür alan için mekânlar ve özetleri
create or replace function public.places_in_bounds(
  p_min_lat double precision,
  p_min_lng double precision,
  p_max_lat double precision,
  p_max_lng double precision
)
returns table (
  id uuid,
  name text,
  category text,
  city text,
  address text,
  lat double precision,
  lng double precision,
  review_count int,
  avg_rating numeric,
  fryer_yes int,
  fryer_no int,
  prep_yes int,
  prep_no int,
  staff_yes int,
  staff_no int,
  gf_menu_yes int,
  sick_count int
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.name, p.category, p.city, p.address, p.lat, p.lng,
    count(r.id)::int,
    round(avg(r.rating)::numeric, 1),
    (count(*) filter (where r.separate_fryer = 'yes'))::int,
    (count(*) filter (where r.separate_fryer = 'no'))::int,
    (count(*) filter (where r.separate_prep = 'yes'))::int,
    (count(*) filter (where r.separate_prep = 'no'))::int,
    (count(*) filter (where r.staff_aware = 'yes'))::int,
    (count(*) filter (where r.staff_aware = 'no'))::int,
    (count(*) filter (where r.gf_menu = 'yes'))::int,
    (count(*) filter (where r.got_sick))::int
  from public.places p
  left join public.place_reviews r on r.place_id = p.id and not r.hidden
  where not p.hidden
    and p.lat between p_min_lat and p_max_lat
    and p.lng between p_min_lng and p_max_lng
  group by p.id
  order by count(r.id) desc, p.created_at desc
  limit 300;
$$;

-- bir mekânın görünür değerlendirmeleri; kullanıcı kimliği dışarı verilmez
create or replace function public.place_reviews_for(p_place_id uuid)
returns table (
  id uuid,
  rating smallint,
  separate_fryer text,
  separate_prep text,
  staff_aware text,
  gf_menu text,
  got_sick boolean,
  comment text,
  visited_on date,
  created_at timestamptz,
  updated_at timestamptz,
  mine boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, r.rating, r.separate_fryer, r.separate_prep, r.staff_aware,
    r.gf_menu, r.got_sick, r.comment, r.visited_on, r.created_at, r.updated_at,
    coalesce(r.user_id = auth.uid(), false)
  from public.place_reviews r
  where r.place_id = p_place_id and not r.hidden
  order by r.updated_at desc
  limit 200;
$$;

revoke all on function public.places_in_bounds(
  double precision, double precision, double precision, double precision)
  from public;
grant execute on function public.places_in_bounds(
  double precision, double precision, double precision, double precision)
  to anon, authenticated;

revoke all on function public.place_reviews_for(uuid) from public;
grant execute on function public.place_reviews_for(uuid) to anon, authenticated;
