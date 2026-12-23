# KadroKurucu 3.0.1+27 — Branş havuzları ve maç kadrosu

Bu paket 03.12.2026 tarihli `kadro_kurucu_app.zip` arşivine göre hazırlanmış yalnızca değişen/yeni dosyaları içerir. Arşivin pubspec sürümü 2.14.0+20, SQL yapısı v300 preview içeriyor. Önerilen yeni sürüm 3.0.1+27; mağazalarda daha yüksek build varsa numarayı artırın.

## Kurulum sırası

1. Mevcut kaynak kodunu ve Supabase veritabanını yedekleyin. Önce test projesinde deneyin. `apply_v2211_multisport.sql`, `apply_v2220_court_sports.sql`, `apply_v300_preview.sql` ve mevcut futbol şemasının önceden uygulanmış olması gerekir. Bunları canlı ortamda körlemesine yeniden çalıştırmayın.
2. Supabase SQL Editor'da `supabase/checks/apply_v301_sport_rosters.sql` içeriğini çalıştırın. Transaction halinde uygulanır. `check_v301_sport_rosters.sql` ile kolon, dört RPC, RLS ve yetkileri kontrol edin. RPC'ler SECURITY INVOKER'dır; anon execute kapalı, authenticated execute açık, işlemin içinde organizatör/admin kontrolü vardır. Canlı ortamda bu SQL çalıştırılmamıştır.
3. ZIP içindeki klasörleri proje köküne aynı yollarla kopyalayın. `pubspec.yaml` dahil. Kendi Supabase config ve platform imzalama dosyalarınızı değiştirmeyin.
4. Proje kökünde `flutter pub get`, `flutter analyze`, `flutter test` çalıştırın. Özellikle `flutter test test/sport_roster_replacement_test.dart`.
5. Mevcut release yapılandırmanızı kullanarak Android AAB ve Codemagic iOS IPA oluşturun. Önce test cihazı/TestFlight. Eski istemciler yeni futbol üyelik alanını bilmediği için tüm istemcileri güncelleyin; karışıklığı önlemek için eski sürümle aynı anda yeni court-only kayıt açmayın.

## Davranış ve veri uyumluluğu
- Eski oyuncuların tümü başlangıçta futbol üyeliğini korur. Daha önce futbol sekmesinden sırf basketbol/voleybol için açılmış oyuncular otomatik olarak ayırt edilemez. Organizatör Futbol > Oyuncular üzerinden bu kişileri futbol havuzundan kaldırabilir. Hesap, ortak oyuncu kimliği, diğer spor profilleri ve geçmiş maç snapshot'ları silinmez.
- Basketbol/voleybol maç merkezi ayrı oyuncu yönetimi ve maç oluşturma seçenekleri gösterir. Yeni kişi sadece seçilen branşa eklenir; mevcut kişi için “Mevcut kişiye branş ekle” seçeneğini kullanın. Aynı kişi birden çok branşta ayrı pozisyon/puanla oynayabilir. Ortak isim ve hesap korunur. Aynı isimde iki ayrı kişi açma kısıtı mevcut şemadan korunmuştur.
- Futbol havuzu artık `football_enabled=true` oyuncuları listeler; başka branştaki mevcut kişiyi futbol adına eklemek için aynı ismi kullanınca ortak kimlik yeniden kullanılır. Futbol havuzundan kaldırmak yalnız üyeliği kapatır.
- Hazır/başlamamış maç detayında “Gelmeyen Oyuncunun Yerine Ekle” düğmesi. Dışarıdaki oyuncu önce ilgili branş havuzunda kayıtlı olmalıdır. Futbolda mevcut takım ve slot sabit tutulur; diğer oyuncular değişmez, denge puanı mevcut TeamResult formülüyle hesaplanır. Katılım durumu giden oyuncuda not_going, gelen oyuncuda going. Court maçlarında mevcut takımdaki roster sırası ve takım sayısı korunur; görsel yerleşim pozisyona göre mevcut sıralamayı kullanır.
- Canlı, skor/olay girilmiş veya tamamlanmış maçlarda bu işlem kapalıdır; mevcut takım içi/arası değiştirme ve sonuç düzenleme akışları korunur. Bu özellik maç öncesi gelmeyen kişi içindir; canlı maç yedek/oyuncu değişikliği değildir.

## Kabul testleri
- Basketbol ve voleybol için iki farklı yeni kişi oluşturun, diğer iki branşta görünmediğini doğrulayın.
- Mevcut futbol oyuncusuna basketbol profili ekleyin; aynı ID, farklı pozisyon/puan. Basketbol profilini kaldırınca futbol kaydı kalmalı. Futboldan kaldırınca diğer profil kalmalı.
- Üç branşta maç kurun; gelmeyen oyuncuyu dışarıdaki doğru branş oyuncusuyla değiştirin; diğer takım/slotlar, oyuncu sayısı ve tekrar açınca kayıt değişmemeli.
- Yanlış branş, kadroda zaten olan oyuncu ve normal oyuncu hesabıyla RPC denemeleri reddedilmeli. İki organizatör farklı cihazda aynı maçı güncellerse eski court revision/futbol roster uyuşmazlığı reddedilmeli.
- Futbolda katılım ve denge yüzdesi; court skor/periyot/set ve MVP; eski maçların okunması; mobil küçük ekran ve geri tuşu test edilmeli.

## Doğrulama sınırı
Kaynak değişiklikleri ve mevcut algoritmanın korunması incelendi. Flutter/Dart SDK ve test PostgreSQL sunucusu bu çalışma ortamında bulunmadığı için derleme, flutter analyze/test, SQL çalıştırma ve mobil cihaz testleri yapılmadı. Paket doğrudan üretime alınmadan önce bu adımlar tamamlanmalıdır.
