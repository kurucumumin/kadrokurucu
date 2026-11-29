# KadroKurucu v2.14 Mobile QA / Responsive Audit

## İncelenen yüzeyler

| Yüzey | Mobil düzen | Safe area / keyboard | Aksiyonlar |
|---|---|---|---|
| Giriş / Kayıt | Bottom sheet | Evet | Full-width CTA |
| Kadro Oluştur | ResponsivePage | Evet | Kartlar compact |
| Saha / Kadro sonucu | Mobile team tabs mevcut | Evet | Share fullscreen |
| Oyuncular | ResponsivePage | Evet | Mobile overflow menu |
| Oyuncu ekle/düzenle | Bottom sheet | Evet | Full-width Save |
| Yetki yönetimi | Stack layout | Evet | Role picker tam genişlik |
| Maçlar | Responsive cards | Evet | Mobile overflow menu |
| Maç planlama | Bottom sheet | Evet | Full-width Planla |
| Maç detay | Fullscreen <600 | Evet | Katılım + timeline |
| Sonuç düzenleme | Fullscreen <600 | Evet | Sticky actions |
| Canlı maç | Fullscreen <700 | Evet | Live event bottom sheet |
| Bildirimler | Bottom sheet <650 | Evet | Deep-link to match |
| İstatistik | ResponsivePage | Evet | Compact segmented switch |
| Gol videosu | Fullscreen mobile | Evet | Auto-hide controls + report |
| Hesap / Ayarlar | Bottom sheet mobile | Evet | Delete/privacy/terms |

## Otomatik test

`test/responsive_layout_test.dart` 320px ve desktop responsive shell davranışını kapsar.

Gerçek Flutter 3.50 analyzer/test/build doğrulaması için `scripts/store_preflight.ps1` kullanılır.
