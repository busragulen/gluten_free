# gluten_free

Çölyak hastaları için barkod ve içindekiler (OCR) taramasıyla glüten analizi yapan Flutter uygulaması.

## Çalıştırma

```bash
flutter pub get
flutter test
flutter run --dart-define-from-file=env.json
```

`env.json` yoksa uygulama yine çalışır: barkod sorgusu yalnızca Open Food Facts'e gider, bildirim ve yönetim ekranları kapalı olur.

## Supabase kurulumu (bir kerelik)

1. supabase.com'da yeni bir proje oluşturun.
2. SQL Editor'da `supabase/migrations/001_init.sql` dosyasının içeriğini çalıştırın.
3. Authentication > Users'tan kendinize e-posta ve şifreyle bir kullanıcı ekleyin, ardından SQL Editor'da:
   ```sql
   insert into public.admins (user_id)
     select id from auth.users where email = 'sizin@epostaniz.com';
   ```
4. Project Settings > API Keys'ten `Project URL` ve `Publishable key` değerlerini alın (eski projelerde `anon public` anahtarı da çalışır).
5. `env.example.json` dosyasını `env.json` olarak kopyalayıp bu değerleri girin. `env.json` git'e eklenmez.

## Yönetim ekranı

Ana ekrandaki "Barkodu çerçeveye hizalayın" yazısına uzun basın. Yönetici hesabıyla giriş yapınca bekleyen bildirimler listelenir. Fotoğraflara bakarak içindekiler metnini düzeltin, glutensiz beyanını işaretleyin ve önizlemeyi kontrol edip onaylayın.

## Akış

- Barkod → önce doğrulanmış ürün tablosu, yoksa Open Food Facts, o da yoksa "ürünü bildir".
- İçindekiler taraması → canlı kamera, liste algılanınca otomatik çekim, riskli kelimeler fotoğrafta işaretlenir.
- Open Food Facts sonuçları hiçbir zaman YEŞİL olmaz; YEŞİL yalnızca beyanlı ambalaj taraması veya doğrulanmış kayıttan gelir.
