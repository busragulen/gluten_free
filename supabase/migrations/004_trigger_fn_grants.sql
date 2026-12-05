-- glutensiz tarayıcı: trigger fonksiyonlarını rpc üzerinden çağrılamaz yap
-- 003_places.sql'den sonra sql editor'da çalıştırın.
-- bu fonksiyonlar yalnızca trigger olarak çalışır; execute yetkisi trigger
-- tetiklenirken kontrol edilmez, bu yüzden geri almak trigger'ları etkilemez.
-- security advisor'daki "security definer function executable" uyarılarını kapatır.

revoke execute on function public.enforce_submission_limits()
  from public, anon, authenticated;
revoke execute on function public.enforce_place_limits()
  from public, anon, authenticated;
revoke execute on function public.enforce_review_rules()
  from public, anon, authenticated;
