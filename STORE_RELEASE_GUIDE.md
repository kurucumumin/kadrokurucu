# KadroKurucu v2.14 — Mobile / Store Release Guide

Bu paket mevcut web sürümünü korurken Android ve iOS mağaza yayını için responsive UI ve uyumluluk katmanı ekler.

## 1. Bu sürümde yapılanlar

- Ortak responsive breakpoint sistemi: `<600`, `600–899`, `>=900`.
- Kadro, Oyuncular, Maçlar ve İstatistik sayfaları ortak responsive page yapısına geçirildi.
- Mobil header sadeleştirildi; Hesap/Ayarlar tek noktaya toplandı.
- Oyuncu ekle/düzenle ve maç planlama telefonda keyboard-aware bottom sheet oldu.
- Maç kartları telefonda dikey/okunabilir düzene geçti; yönetim işlemleri üç nokta menüsüne alındı.
- Kadro paylaşım ekranı mobilde fullscreen + pinch/zoom önizleme oldu.
- Minimum dokunma hedefleri 44–48 px olacak şekilde tema güncellendi.
- SafeArea ve klavye davranışları güçlendirildi.
- Gizlilik Politikası, Kullanım Koşulları ve harici Hesap Silme sayfaları eklendi.
- Uygulama içinden iki aşamalı hesap silme eklendi.
- Gol videosu yüklemeden önce UGC koşul kabulü eklendi.
- Gol videosu görüntüleyicide içerik bildirme eklendi.
- Supabase `content_reports` + RLS ve JWT-korumalı `delete-account` Edge Function eklendi/deploy edildi.
- Store ikon kaynağı ve Google Play feature graphic eklendi.

## 2. Gereken bilgiler

Store'a göndermeden önce aşağıdaki değerleri kendi geliştirici hesaplarınla eşleştir:

- Android applicationId (varsayılan: `com.kadrokurucu.app`)
- Apple Bundle ID (varsayılan: `com.kadrokurucu.app`)
- Apple Developer Team / signing certificate
- Google Play upload keystore
- Destek e-postası (pakette: `support@kadrokurucu.com`)

Bu değerler için `STORE_CONFIG.example.json` şablonu var.

## 3. Flutter'ı güncelle

Store hazırlık scripti Flutter 3.50+ ister:

```powershell
flutter channel stable
flutter upgrade
flutter --version
flutter doctor -v
```

## 4. Platform klasörlerini üret ve ayarla

Proje kökünde:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

.\scripts\prepare_mobile_store.ps1 `
  -AndroidApplicationId "com.kadrokurucu.app" `
  -IosBundleId "com.kadrokurucu.app" `
  -AppName "KadroKurucu"
```

Script:

- eksikse Android/iOS platform klasörlerini Flutter 3.50 ile üretir,
- Android compile/target SDK 36 ve minSdk 24 ayarlar,
- iOS deployment target 15.0 ayarlar,
- Bundle/Application ID'leri uygular,
- app icon'larını üretir.

## 5. Supabase

Bu çalışma sırasında canlı projeye aşağıdakiler zaten uygulandı:

- `mobile_store_compliance_v214`
- `v214_security_performance_hardening`
- `delete-account` Edge Function

Repo içinde karşılıkları:

- `supabase/migrations/20261121_mobile_store_compliance.sql`
- `supabase/migrations/20261121_v214_security_performance_hardening.sql`
- `supabase/functions/delete-account/index.ts`

Yeni bir Supabase projesine kurulum yaparsan migration dosyalarını sırayla uygula ve Edge Function'ı deploy et.

### Supabase Auth son güvenlik ayarı

Dashboard'da **Leaked Password Protection** özelliğini aç. Supabase Security Advisor'da kalan ilgili uyarı budur.

## 6. Preflight

```powershell
.\scripts\store_preflight.ps1
```

Bu script:

- `flutter pub get`
- `flutter analyze`
- `flutter test`
- Android `.aab` release build
- macOS'ta iOS `.ipa` release build

çalıştırır.

## 7. Android Play Store build

Windows/macOS/Linux:

```powershell
flutter build appbundle --release --dart-define-from-file=supabase.dev.json
```

Çıktı:

`build/app/outputs/bundle/release/app-release.aab`

Play Console'da upload key / Play App Signing yapılandırmasını tamamla.

## 8. iOS App Store build

iOS build ve imzalama macOS + Xcode 26+ gerektirir.

```bash
flutter pub get
flutter build ipa --release --dart-define-from-file=supabase.dev.json
```

Ardından Xcode/Transporter ile App Store Connect'e yükle.

## 9. Store metadata

### Privacy URL
`https://kadrokurucu.com/privacy.html`

### Account deletion URL
`https://kadrokurucu.com/account-delete.html`

### Terms URL
`https://kadrokurucu.com/terms.html`

Bu üç dosyayı web publish sırasında `public_html` köküne de yükle.

## 10. App Review / Play review test hesabı

Store inceleme ekibine bütün rolleri test edebileceği bir demo hesap sağlamak en güvenli yoldur. En azından:

- giriş yapılabilir bir Organizer/Admin demo hesabı,
- örnek oyuncular,
- planlanmış ve tamamlanmış maç,
- gol videosu test edilebilecek bir maç

hazır olsun.

## 11. Manuel cihaz test matrisi

### Dar telefon (320–375 px)
- Login/Register klavye açıldığında CTA görünür.
- Header taşmıyor.
- 4 alt navigasyon etiketi okunuyor.
- Kadro sayfası yatay overflow üretmiyor.
- Oyuncu ekle/düzenle bottom sheet scroll oluyor.
- Maç planlama bottom sheet scroll oluyor.
- Maç kartları ve aksiyon menüsü taşmıyor.
- Maç detay / skor / canlı maç fullscreen çalışıyor.
- Bildirim merkezi bottom sheet kullanılabilir.
- Video player safe area içinde.

### Büyük telefon / tablet
- İçerik max-width içinde ortalanıyor.
- Saha/kadro alanları oranlarını koruyor.

### Hesap / mağaza uyumluluk
- Privacy/Terms linkleri login ekranından ve Ayarlar'dan açılıyor.
- Hesap silme iki aşamalı onaydan sonra çalışıyor.
- Video yükleme ilk kullanımda koşul kabulü istiyor.
- Video `Bildir` işlemi kayıt oluşturuyor.

## 12. Play Console veri güvenliği / App Store privacy

Gerçek davranışa göre mağaza formlarını doldur. Bu sürümde işlenen başlıca veri kategorileri:

- E-posta / hesap kimliği
- Kullanıcı tarafından girilen oyuncu profili
- Maç, katılım ve performans verileri
- Kullanıcı tarafından yüklenen kısa videolar

Uygulama reklam SDK'sı içermez. Supabase Auth/Database/Storage altyapısı kullanılır.

## 13. Onay garantisi

Kod mağaza teknik/politika gereksinimlerine göre hazırlanmıştır; ancak Apple/Google inceleme kararı ayrıca metadata, geliştirici hesabı, signing, privacy form cevapları, ekran görüntüleri ve inceleme sırasında sunulan hesap/verilerden etkilenir. Hiçbir kod paketi mağaza onayını tek başına garanti edemez.
