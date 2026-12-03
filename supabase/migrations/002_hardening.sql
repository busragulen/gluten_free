-- glutensiz tarayıcı: atomik onay, anonim oturum, hız sınırı, dosya yolu kontrolü
-- 001_init.sql'den sonra sql editor'da çalıştırın.
-- ön koşul: authentication > sign in / providers > "allow anonymous sign-ins" açık olmalı.
-- bu sürümden itibaren bildirim göndermek için oturum gerekir (uygulama otomatik
-- olarak anonim oturum açar); oturumsuz eski istemciler bildirim gönderemez.

-- 1) bildirimi kimin gönderdiği

alter table public.submissions
  add column if not exists submitted_by uuid
    default auth.uid()
    references auth.users (id) on delete set null;

create index if not exists submissions_submitted_by_idx
  on public.submissions (submitted_by, created_at desc);

create index if not exists submissions_barcode_status_idx
  on public.submissions (barcode, status);

-- 2) dosya yolu kuralı: <kullanıcı-id>/<barkod>/<24 hex>/(ingredients|front).jpg

create or replace function public.submission_path_ok(
  p_path text,
  p_barcode text,
  p_file text
)
returns boolean
language sql
stable
set search_path = public
as $$
  select auth.uid() is not null
    and p_path ~ '^[0-9a-f-]{36}/[0-9A-Za-z]{1,32}/[0-9a-f]{24}/(ingredients|front)\.jpg$'
    and split_part(p_path, '/', 1) = auth.uid()::text
    and split_part(p_path, '/', 2) = regexp_replace(p_barcode, '[^0-9A-Za-z]', '', 'g')
    and split_part(p_path, '/', 4) = p_file || '.jpg';
$$;

-- yüklenen fotoğraf gerçekten var mı ve bu kullanıcıya mı ait
-- (storage.objects'i kullanıcı okuyamadığı için security definer)
create or replace function public.submission_photo_exists(p_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from storage.objects o
    where o.bucket_id = 'submissions'
      and o.name = p_path
      and o.owner_id = auth.uid()::text
  );
$$;

-- fotoğraf yükleme: yol kuralı + kullanıcı başına saatte en fazla 10 dosya
create or replace function public.can_upload_submission_photo(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and p_name ~ '^[0-9a-f-]{36}/[0-9A-Za-z]{1,32}/[0-9a-f]{24}/(ingredients|front)\.jpg$'
    and split_part(p_name, '/', 1) = auth.uid()::text
    and (
      select count(*) from storage.objects o
      where o.bucket_id = 'submissions'
        and o.owner_id = auth.uid()::text
        and o.created_at > now() - interval '1 hour'
    ) < 10;
$$;

-- 3) hız sınırı: kullanıcı başına saatte 5, günde 20 bildirim;
--    aynı barkod için en fazla 5 bekleyen bildirim

create or replace function public.enforce_submission_limits()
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

  new.submitted_by := v_uid;
  if public.is_admin() then
    return new;
  end if;

  -- aynı kullanıcının eşzamanlı istekleri sınırı aşamasın
  perform pg_advisory_xact_lock(hashtext('submission:' || v_uid::text));

  if (select count(*) from public.submissions
        where submitted_by = v_uid
          and created_at > now() - interval '1 hour') >= 5
     or (select count(*) from public.submissions
        where submitted_by = v_uid
          and created_at > now() - interval '1 day') >= 20 then
    raise exception 'çok fazla bildirim gönderildi'
      using errcode = 'P0001', hint = 'rate_limited';
  end if;

  if (select count(*) from public.submissions
        where barcode = new.barcode and status = 'pending') >= 5 then
    raise exception 'bu barkod için çok fazla bekleyen bildirim var'
      using errcode = 'P0001', hint = 'barcode_queue_full';
  end if;

  return new;
end;
$$;

drop trigger if exists submissions_limits on public.submissions;
create trigger submissions_limits
  before insert on public.submissions
  for each row execute function public.enforce_submission_limits();

-- 4) politikalar: anonim (oturumsuz) erişim kapatıldı

drop policy if exists "submissions insert" on public.submissions;
create policy "submissions insert" on public.submissions
  for insert to authenticated
  with check (
    status = 'pending'
    and reviewer is null
    and reviewed_at is null
    and submitted_by = auth.uid()
    and public.submission_path_ok(ingredients_photo_path, barcode, 'ingredients')
    and public.submission_photo_exists(ingredients_photo_path)
    and (
      front_photo_path is null
      or (
        public.submission_path_ok(front_photo_path, barcode, 'front')
        and split_part(front_photo_path, '/', 3)
          = split_part(ingredients_photo_path, '/', 3)
        and public.submission_photo_exists(front_photo_path)
      )
    )
  );

drop policy if exists "submission photos upload" on storage.objects;
create policy "submission photos upload" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'submissions'
    and public.can_upload_submission_photo(name)
  );

-- 5) atomik onay / ret: ürün kaydı ve bildirim durumu tek işlemde

create or replace function public.approve_submission(
  p_submission_id uuid,
  p_name text,
  p_ingredients_text text,
  p_brand text default null,
  p_traces_text text default null,
  p_gluten_free_claim boolean default false
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_barcode text;
  v_reviewer text := auth.jwt() ->> 'email';
begin
  if not public.is_admin() then
    raise exception 'yetki yok' using errcode = '42501';
  end if;
  if coalesce(btrim(p_name), '') = '' or coalesce(btrim(p_ingredients_text), '') = '' then
    raise exception 'ürün adı ve içindekiler zorunlu' using errcode = '22023';
  end if;

  -- önce bildirimi kilitleyip kapat: iki yönetici aynı anda onaylayamaz
  update public.submissions
     set status = 'approved',
         reviewer = v_reviewer,
         reviewed_at = now()
   where id = p_submission_id
     and status = 'pending'
  returning barcode into v_barcode;

  if v_barcode is null then
    raise exception 'bildirim bulunamadı veya zaten incelendi'
      using errcode = 'P0002', hint = 'already_reviewed';
  end if;

  insert into public.products as p (
    barcode, name, brand, ingredients_text, traces_text,
    gluten_free_claim, verified_by, verified_at, updated_at
  ) values (
    v_barcode,
    btrim(p_name),
    nullif(btrim(p_brand), ''),
    btrim(p_ingredients_text),
    nullif(btrim(p_traces_text), ''),
    p_gluten_free_claim,
    v_reviewer,
    now(),
    now()
  )
  on conflict (barcode) do update set
    name = excluded.name,
    brand = excluded.brand,
    ingredients_text = excluded.ingredients_text,
    traces_text = excluded.traces_text,
    gluten_free_claim = excluded.gluten_free_claim,
    verified_by = excluded.verified_by,
    verified_at = excluded.verified_at,
    updated_at = excluded.updated_at;
end;
$$;

create or replace function public.reject_submission(p_submission_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'yetki yok' using errcode = '42501';
  end if;
  update public.submissions
     set status = 'rejected',
         reviewer = auth.jwt() ->> 'email',
         reviewed_at = now()
   where id = p_submission_id
     and status = 'pending';
  if not found then
    raise exception 'bildirim bulunamadı veya zaten incelendi'
      using errcode = 'P0002', hint = 'already_reviewed';
  end if;
end;
$$;

revoke execute on function public.approve_submission(uuid, text, text, text, text, boolean)
  from public, anon;
grant execute on function public.approve_submission(uuid, text, text, text, text, boolean)
  to authenticated;
revoke execute on function public.reject_submission(uuid) from public, anon;
grant execute on function public.reject_submission(uuid) to authenticated;
