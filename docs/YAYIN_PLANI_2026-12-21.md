# KadroKurucu | Kaynak kod incelemesi ve yayın planı

**21 Aralık 2026 · Yerel sürüm 3.1.1+30 · Hedef 31 Aralık 2026**

Hedef, birbirinden bağımsız spor gruplarına web, Android ve iOS üzerinden aynı ürünü sunmak. Mevcut sürüm tek oyuncu havuzuyla maç yönetiminde güçlü. Farklı gruplara açılmadan önce çözülmesi gereken ana konu, her grubun oyuncularını, yetkilerini, maçlarını ve geçmişini ayırmak.

**Önerim** 31 Aralık için üç platformda aynı senaryoyu geçen bir sürüm hedeflemek. Herkese açık ortak yayın, iki mağazanın onayına ve aşağıdaki erişim testlerinin geçmesine bağlı. Test dağıtımı bu hedefe hazırlık aşamasıdır. Mağazalardan biri gecikirse ortak lansman tarihi de kayar.

## Bugün uygulamada neler var?

| Alan | Kaynak kodda bulunan işlevler | İlk yayına etkisi |
|---|---|---|
| Hesap | E-posta ve şifreyle kayıt, giriş, misafir, oyuncu daveti, oyuncu, organizatör ve admin rolleri | Topluluk daveti ve oyuncu bağlama ayrı akışlar. Şifre sıfırlama akışı bulamadım. |
| Maç günü | Yaklaşan maç, katılım ve yanıtı geri çekme, eksikler, hatırlatma, uygulama içi bildirimler, açık MVP oylamaları | Ana sayfa seçili grubu göstermeli. Paylaşım bugün genel site adresine gidiyor. |
| Futbol | 6v6, 7v7, 8v8, dizilişler, mevki dengesi, oyuncuyu takıma sabitleme, alternatif kadro, yedek değişimi ve paylaşım | Geçmişi olan oyuncuda temel puan %70, son beş tamamlanmış maçın ağırlıklı formu %30. Futbol etiketinde 5v5 geçiyor ama kadro tipi desteklemiyor. |
| Maç takibi | Canlı süre, duraklatma, skor, gol, asist, kart, kısa video, sonuç düzenleme, maç geçmişi | Maç ve kadro birlikte kaydedilmeli. İnternet kesildiğinde eski kadro korunmalı. |
| Profil ve istatistik | Fotoğraf, biyografi, yetenekler, kurgusal piyasa değeri, kariyer, sezon, sıralamalar, MVP, maç öncesi tahmin | Form ve istatistik yalnız ilgili grubun geçmişinden hesaplanmalı. |
| Basketbol ve voleybol | Ayrı oyuncu profilleri, takım dengeleme, periyot veya set, maç olayları, MVP ve sezon görünümü | Maçlar branşa göre ayrılıyor. Gruba göre de ayrılmaları gerekiyor. |
| Topluluklar | Topluluk oluşturma, tek kullanımlık davet, lig, elle fikstür ve skor, puan tablosu | Mevcut üyelik tablosu başlangıç noktası. Lig fikstürleri ana maçlardan bağımsız. |
| Ortak kasa | TRY ve EUR katkı, hedef, satın alma ve bakiye kaydı. Para transferi yapılmıyor. | Bakiye bugün yalnızca para birimine bağlı. Her gruba ayrı kasa gerekiyor. |

Kodun ana akışı [main.dart](../lib/main.dart) üzerinden yerel kayıtları yükleyip Supabase ile eşitliyor. [HomeShell](../lib/screens/home_shell.dart) ekranları, [AppController](../lib/services/app_controller.dart) oturumu ve futbol verisini yönetiyor. [Takım üretimi](../lib/services/team_generator.dart) ayrı bir servis. [Salon sporları](../lib/services/court_game_repository.dart), [profiller](../lib/services/player_profile_repository.dart) ve [kasa](../lib/services/team_fund_repository.dart) farklı servislerde. [Topluluk sayfası](../lib/screens/community_page.dart) doğrudan Supabase sorguluyor. Grup seçimini bu katmanların tamamına taşımak gerekiyor.

## Yerel doğrulama sonuçları

| Kontrol | 21 Aralık'taki sonuç |
|---|---|
| Sürüm ve Git | [pubspec.yaml](../pubspec.yaml) ve [uygulama sürümü](../lib/models/app_version.dart) 3.1.1+30. Son Git kaydı 2.14.0. İnceleme başlangıcında 69 dosya değiştirilmiş, 87 dosya takibe alınmamıştı. Yeni ekranlar, testler ve SQL dosyaları dahil. Temiz bir Git kopyası aynı ürünü henüz vermiyor. |
| Test | 15 dosyada 47 test hem Flutter 3.38.1 hem 3.50.1 ile geçti. İkinci çalıştırmada ayrı test kopyasında 9 bağımlılık değişti. Kadro, katılım, maç geçmişi, küçük ekran, kasa hesapları ve tahmin kuralları örnekler arasında. Grup yetkisi, Supabase bağlantısı ve cihazda uçtan uca kullanım bu sonuçla doğrulanmış sayılmaz. |
| Statik analiz | 0 hata, 1 uyarı, 141 bilgi bildirimi. [Canlı maç ekranında](../lib/widgets/live_match_dialog.dart) kullanılmayan içe aktarım var. 130 bildirim eski API kullanımına, 4 bildirim asenkron işlem sonrası ekran bağlamına ilişkin. [Mağaza betiği](../scripts/store_preflight.ps1) düz analiz çalıştırdığı için bu bildirimler paketleme adımını durdurabilir. |
| Web | Node sürüm testi ve ayrı dizinde Flutter web üretim derlemesi geçti. Üretilen sürüm dosyası 3.1.1+30. Mevcut web yayınına dokunulmadı. |
| Android | Flutter 3.38.1 ve mevcut bağımlılık kilidiyle ayrı kopyada debug derlemesi [Gradle Kotlin bölümünde](../android/app/build.gradle.kts) durdu. Flutter 3.50.1 ile x64 emülatör APK'sı başarıyla derlendi. Üç eklenti Kotlin uyumluluk uyarısı verdi. ARM paketlerinin uzun süren indirmesi sırasında telefon derlemesi durduruldu. Gerçek cihaz ve imzalı mağaza paketi denenmedi. |
| iOS | Windows'ta iOS derlemesi yapılmadı. [Info.plist](../ios/Runner/Info.plist) dosyasında fotoğraf izni dört farklı sözlükte yer alıyor. [Hazırlık betiği](../scripts/prepare_mobile_store.ps1) tüm sözlük kapanışlarına ekleme yapıyor. Yalnızca kökte ve hem fotoğraf hem video seçimini açıklayan bir metinle bırakılmalı. |
| Veritabanı | 14 migration ve ayrıca 10 adet `checks/apply_*.sql` var. Canlı veritabanına bağlanılmadı. Hangi değişikliklerin uygulandığı ve gerçek erişim kuralları doğrulanmadı. |

**Yayın hazırlığı** Kullanılan Flutter sürümünü ekip ve derleme ortamı için sabitle. Takip edilecek dosyaları ayrı ayrı gözden geçir, yerel yapılandırma ve imza dosyalarını dışarıda bırak. [Gizlilik sayfası](../web/privacy.html) profil fotoğrafı, boy, kilo, tahmin ve kasa kayıtlarını açıklamıyor. Açık özelliklerin görünürlük ve saklama davranışlarıyla metni eşleştir.

## Yayından önce çözülmesi gerekenler

| Öncelik | Kodda görülen durum | Bittiğini nasıl anlarız? |
|---|---|---|
| 1 | [Topluluk SQL'i](../supabase/checks/apply_v300_preview.sql) üyelik ve fikstürü ayırıyor. [Ana sorgular](../lib/services/supabase_repository.dart) ve [roller](../lib/models/user_role.dart) grup seçmiyor. [Eski SQL](../supabase/migrations/20261014_v2_8_auth_attendance_assists_leaderboards.sql) misafir okumalarına da izin veriyor. | A grubunun yöneticisi B'de üye değilse B'nin özel verilerini okuyamaz veya değiştiremez. İki gruba üyeyse her grupta kendi rolü geçerli olur. |
| 2 | [Yerel saklama](../lib/services/storage_service.dart) aynı cihazdaki hesaplar için aynı oyuncu ve maç anahtarlarını kullanıyor. Çıkışta listeler temizlenmiyor. İlk ekran buluttan önce önbelleği gösteriyor. | Hesap veya grup değiştiğinde ve bağlantı kesildiğinde önceki veriler bir an bile görünmez. Eski istekler yeni gruptaki ekranı değiştiremez. |
| 3 | [Futbol oyuncusu ekleme](../supabase/checks/apply_v301_sport_rosters.sql) isim üzerinden mevcut kayıt arıyor. Hesap bağlantısı tek oyuncu varsayıyor. Saha seçenekleri [iki sabit tesise](../lib/models/match_atmosphere.dart) bağlı. | İki grupta aynı isimle farklı oyuncular eklenebilir. Aynı hesap iki grupta farklı puan ve mevki kullanabilir. Organizatör kendi sahasını yazabilir. |
| 4 | [Maç kaydetme ve kadro yenileme](../lib/services/supabase_repository.dart) birden çok istekte çalışıyor. Eski kadro silindikten sonra yeni kadronun yazılması başarısız olabilir. | Tek veritabanı işlemiyle değişiklikler birlikte tamamlanır veya geri alınır. Aynı istek tekrarlandığında çift kayıt oluşmaz. Başlamış maçın kadrosu yanlışlıkla sıfırlanmaz. |
| 5 | [Hesap silme](../supabase/functions/delete-account/index.ts) futbol verisine odaklı. Mevcut şemada grup sahibinin hesabı silinince topluluk ve fikstürleri de zincirleme silinebilir. | Sahiplik devri veya açıkça onaylanan grup kapatma akışı var. Silme, eski kadrolar, profil ve medya dahil test edildi. Başka üyelerin geçmişi yanlışlıkla kaybolmuyor. |
| 6 | [Yeni maç alanları](../supabase/checks/apply_v311_profiles_predictions.sql) istemci tarafından doğrudan sorgulanıyor. Son SQL değişiklikleri iki dizine dağılmış. | Temiz test veritabanı ve mevcut verilerin anonimleştirilmiş kopyası aynı sürüme yükseltilebiliyor. Eski uygulamanın davranışı ve geri dönüş denendi. |

### Önerilen grup modeli

1. Mevcut `communities` ve `community_members` yapısını kullan. Sahip, organizatör ve oyuncu yetkilerini üyelikte tanımla. Platform yönetimini ayrı tut. Grubu oluşturan kişi ilk maçını ek yetki istemeden planlayabilsin.
2. Giriş hesabını grup içi oyuncu kaydından ayır. Hesabı olmayan oyuncu eklenebilsin. Davet, doğru gruptaki oyuncuyla eşleşsin. Üye olmayan kişi sadece giriş, kayıt, davet ve grup oluşturma seçeneklerini görsün.
3. Oyuncu, maç ve kasa kayıtlarına grup bağını ekle. Kadro, katılım, oy, bildirim ve medya için ilgili maç veya üyelik üzerinden aynı gruba ait olmayı doğrula. Supabase satır düzeyi erişim kurallarını, sunucu fonksiyonlarını ve dosya erişimini birlikte güncelle.
4. Önce oturumu ve üyeliği doğrula, sonra seçili grubun verisini yükle. Grup değişiminde bildirim aboneliklerini, bekleyen işlemleri ve önbelleği ayır. Paylaşılan bağlantı üyelik kontrolünden geçsin.
5. Eski kayıtların sahipliğini doğrula. Tek gruba ait oldukları doğrulanırsa o gruba taşı. Belirsiz kayıtları eşleştirilene kadar kapalı tut. Geçişten önce ve sonra oyuncu, maç, gol ve kasa toplamlarını karşılaştır. Eski istemciler için genel okuma yetkilerini açık bırakma.

## 21–31 Aralık çalışma planı

Tarihler planlama hedefidir. Mağaza ve yazılım hazırlıkları aynı gün başlamalı. İlk üç gün içinde hem grup modelinin hem de iki mobil paketin doğrulanması iddialı bir hedef.

| Tarih | Ürün ve veri çalışması | Yayın çalışması ve karar |
|---|---|---|
| 21 Aralık | Mevcut 3.1.1 dosyalarını ve SQL sırasını kayda al. Test ortamını ayır. İki örnek grup oluştur. | Play Console'da üretim erişimini ve kapalı test durumunu kontrol et. App Store Connect kaydını, macOS derleme ortamını ve imzalamayı hazırla. |
| 22–23 Aralık | Üyelik, roller, grup seçimi, davet, oyuncu eşleştirme ve ana sorguları tamamla. Eski verilerin geçişini prova et. | Android test paketi ve ilk iOS TestFlight derlemesini hazırla. Gerçek cihazlarda açılış ve giriş dene. |
| 24 Aralık | İki grubun birbirinden ayrıldığını ve temel maç akışını doğrula. Tüm açık modülleri kapsa. | **İlk karar günü.** Hazırsa mağazalara gönder. Hazır değilse inceleme için kalan süre daralır. Geçmeyen sürümü göndermeden takvimi güncelle. |
| 25–27 Aralık | İki organizatör ve gerçek oyuncularla birer maç tamamla. Bağlantı kopması, hesap değişimi ve üyelik iptalini dene. | Geri bildirimleri düzelt. Mağaza açıklamaları, ekran görüntüleri, inceleme hesabı, destek adresi ve gizlilik beyanlarını son kez karşılaştır. |
| 28–29 Aralık | Yedekten dönüşü prova et. Eski uygulama ve web önbelleğiyle yükseltmeyi sına. | Mağaza durumlarını kontrol et. Son adayın web, Android ve iOS davranışlarını karşılaştır. |
| 30–31 Aralık | İlk kayıt, davet, maç kaydı ve hata oranlarını izle. | İki mağaza hazırsa ortak yayını ve duyuruyu koordine et. Biri bekliyorsa üç platformu testte tutup ortak yayın tarihini yeniden belirlemek önerilir. |

**Kapsam önerisi** İlk sırada grup oluşturma, davet, saha, futbol kadrosu, katılım, skor ve grup istatistiği var. Basketbol, voleybol, kasa, medya, tahmin ve ligler de aynı erişim testlerinden geçmeli. Yetişmeyen modülleri ilk sürümde kapatmak ayrı bir ürün kararıdır. Bu durumda sunucu erişimi de kapatılmalı. Mevcut işlevlerde değişiklik yapılmadı.

### Mağaza takvimini belirleyen koşullar

- **Android** — Üretim erişimi henüz bilinmiyor. [Google'ın test şartları](https://support.google.com/googleplay/android-developer/answer/14151465?hl=tr) kapsamındaki 13 Kasım 2023 sonrası kişisel hesaplarda en az 12 kişinin 14 gün kesintisiz kapalı teste kayıtlı olması gerekiyor. Süre 21 Aralık'ta başlarsa üretim erişimine en erken 4 Ocak 2027'de başvurulabilir. Bu tarih yayın tarihi değildir.
- **Zamanlama** — [Google Play](https://support.google.com/googleplay/android-developer/answer/9859654?hl=tr) inceleme için en az bir hafta pay öneriyor. İlk yayında yönetilen yayınlama kullanılamıyor. Ortak duyuruyu üç bağlantı çalıştığında yapmak, aynı dakika görünür olma sözü vermekten daha güvenilir.
- **iOS** — Apple Developer hesabı var, ilk yükleme henüz yapılmadı. [Derlemeyi yükleme](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) ve [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) adımlarını ilk günlerde dene. [Apple'ın manuel yayın seçeneği](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option/) onaydan sonra beklemeye izin veriyor. Yayın komutundan sonra görünürlük 24 saati bulabilir.

## Kabul testi

- [ ] A ve B gruplarında aynı adı taşıyan iki oyuncu var. Kadro, form, katılım, MVP ve puanlar karışmıyor.
- [ ] Aynı kişi A'da organizatör, B'de oyuncu. B'de maç yönetemiyor. Üçüncü bir hesap ve misafir her iki grubun özel kayıtlarına erişemiyor. Bu sonuç hem ekranda hem sunucu testlerinde doğrulanıyor.
- [ ] Gruptan çıkan kişi eski bağlantıyla maç, fotoğraf veya video açamıyor. Aynı cihazda hesap değişiminden sonra eski içerik görünmüyor.
- [ ] Organizatör 12 oyuncuyla 6v6 maç kuruyor. Bir oyuncu vazgeçiyor, yedek giriyor, skor kaydediliyor. Yeniden girişte tüm katılımcılar doğru sonucu görüyor.
- [ ] Bağlantı kesilmesi ve iki eşzamanlı düzenleme kadroyu kaybettirmiyor. Geçmiş maç toplamları veri geçişinden sonra aynı.
- [ ] Web, Android ve iOS'ta kayıt, davet, maç, çıkış ve hesap silme deneniyor. Açık olan her branş, kasa ve medya için iki grup testi tekrarlanıyor.
- [ ] Her iki mağazanın yayın durumu, web sürümü ve geri dönüş paketi doğrulanıyor.
