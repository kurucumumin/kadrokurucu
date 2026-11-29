# KadroKurucu v2.14 Mobile Store Ready

KadroKurucu; 6v6/7v7/8v8 kadro oluşturma, taktik, maç planlama, katılım, canlı maç, skor/event, oyuncu performansı, MVP, bildirim, davet ve kısa gol videosu özelliklerini içeren Flutter + Supabase uygulamasıdır.

## Başlangıç

1. `supabase.dev.example.json` dosyasını `supabase.dev.json` olarak kopyala ve publishable Supabase bilgilerini gir.
2. Flutter stable 3.50+ kullan.
3. `scripts/prepare_mobile_store.ps1` ile Android/iOS platform klasörlerini oluştur/konfigüre et.
4. `scripts/store_preflight.ps1` ile analyze/test/release build çalıştır.

Ayrıntılı adımlar için `STORE_RELEASE_GUIDE.md` dosyasını oku.

## Güvenlik

- Frontend yalnızca Supabase publishable/anon key kullanmalıdır.
- `service_role` hiçbir zaman uygulamaya veya `supabase.dev.json` içine yazılmamalıdır.
- Gol videoları private Storage bucket içinde tutulur.
- UGC yüklemeden önce kullanım koşulları kabulü zorunludur.
- İçerik raporlama ve video yükleyicisini engelleme desteklenir.
- Hesap silme JWT-korumalı Supabase Edge Function ile yapılır.
