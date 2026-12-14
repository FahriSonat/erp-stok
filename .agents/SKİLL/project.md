# Stok Pilot — Proje Dokümantasyonu (`project.md`)

## 1. Proje Kimliği ve Genel Bakış

**Stok Pilot** (`stok_pilot`), küçük ve orta ölçekli işletmeler için geliştirilmiş, çevrimdışı öncelikli (offline-first) çalışabilen, rol tabanlı yetkilendirmeye sahip, Türkçe arayüzlü bir **stok takip, değerleme ve raporlama** uygulamasıdır.

- **Paket Adı:** `stok_pilot`
- **Sürüm:** `1.1.0+2`
- **Dil / Lokalizasyon:** Türkçe (`tr` / `tr_TR`), para birimi `₺` (TL)
- **Hedef Platformlar:** Web, Android, iOS, Windows (Flutter çoklu platform)
- **SDK Gereksinimi:** Dart `>=3.8.0 <4.0.0` (Flutter `3.47.5` / Dart `3.13.4` ile geliştirilmiş ve web release derlemesi doğrulanmıştır)
- **Çalışma Modları:**
  1. **Yerel Mod (Varsayılan):** Hiçbir bulut hesabı gerektirmez; veriler cihazda Hive kutusunda (`stok_local`) saklanır.
  2. **Bulut Modu (Supabase):** `--dart-define-from-file=config.json` ile `SUPABASE_URL` ve `SUPABASE_ANON_KEY` verildiğinde etkinleşir; veriler `stok_cloud_<host>` Hive kutusunda önbelleklenir ve Supabase PostgreSQL ile senkronize edilir.

---

## 2. Temel İş Kuralları ve Kapsam

Uygulamanın finansal ve operasyonel sınırları net biçimde tanımlanmıştır:

1. **Alış Maliyeti Bazlı Değerleme:** Tüm stok değerleri **TL alış maliyeti** üzerinden hesaplanır. Satış fiyatı, ciro veya kâr/zarar hesabı yapılmaz.
2. **Silme Yerine Defter (Ledger) Yaklaşımı:** Ürünler ve stok hareketleri silinmez. Hatalı işlemler yeni düzeltme hareketleriyle dengelenir; her değişiklik kalıcı bir `StockEvent` kaydı üretir.
3. **Eksi Stok Yasağı:** Mevcut stoktan fazla çıkış yapılamaz (`outgoing && amount > available`). Sıfır, negatif veya sonlu olmayan (`NaN`, `Infinity`) miktarlar hem istemcide hem sunucuda reddedilir.
4. **Maliyet Değişiminde Yeniden Değerleme:** Bir ürünün birim alış maliyeti güncellendiğinde eldeki mevcut stok yeniden değerlenir ve oluşan değer farkı (`quantity * (newCost - oldCost)`) `edit` türünde bir hareket olarak tarihçeye işlenir.
5. **Birim Koruması:** Stok miktarı sıfır değilken (`quantity != 0`) ürünün stok birimi değiştirilemez; otomatik birim dönüşümü (ör. kg ↔ gram) yapılmaz.
6. **Kritik Sınır ve Dondurma (Freeze):**
   - **Kritik Sınır (`threshold`):** Seçilen stok biriminde ondalıklı değer alabilir. Stok bu değere eşit veya altına indiğinde (`quantity <= threshold`) düşük stok uyarısı üretir; işlem engellemez.
   - **Stok İşlemlerini Dondurma (`isFrozen`):** Admin tarafından açılıp kapatılır. Dondurulan üründe **admin dahil** hiç kimse stok girişi veya çıkışı yapamaz; stok miktarı, ürün bilgisi ve yönetici mesajı görünür kalır.
7. **Yönetici Mesajı (`adminMessage`):** Admin tarafından ürün bazında tüm kullanıcılara gösterilen bilgilendirme notudur (işlemleri tek başına engellemez).

---

## 3. Teknoloji Yığını ve Bağımlılıklar

### 3.1. Flutter / Dart Bağımlılıkları (`pubspec.yaml`)

| Paket | Sürüm Kısıtı | Kullanım Amacı |
| :--- | :--- | :--- |
| `flutter` | SDK | Çekirdek UI ve çoklu platform motoru |
| `flutter_localizations` | SDK | Türkçe (`tr`) tarih, saat ve Material widget yerelleştirmesi |
| `hive_flutter` | `^1.1.0` | Cihaz içi NoSQL anahtar-değer depolama (Web'de IndexedDB) |
| `fl_chart` | `^1.2.0` | Stok değeri çizgi grafiği (`LineChart`) ve tüketim çubuk grafiği (`BarChart`) |
| `intl` | `any` | `tr_TR` para (`₺`), sayı ve tarih biçimlendirme |
| `uuid` | `^4.5.1` | Ürün ve stok hareketleri için benzersiz v4 UUID üretimi |
| `cryptography` | `^2.7.0` | Yerel parolalar için PBKDF2-HMAC-SHA256 (210.000 tur) özetleme ve rastgele tuz üretimi |
| `supabase_flutter` | `^2.17.2` | Bulut kimlik doğrulama (`auth`), profil sorgulama ve RPC çağrıları |
| `flutter_local_notifications` | `^19.4.0` | Android, iOS ve Windows cihazlarında yerel düşük stok bildirimleri |
| `excel` | `^4.0.6` | Çok sayfalı `.xlsx` çalışma kitabı üretimi |
| `file_saver` | `^0.4.0` | Üretilen `.xlsx` ve `.csv` dosyalarını platform dosya kaydetme akışıyla indirme |

### 3.2. Geliştirme ve Test Bağımlılıkları

- `flutter_test` (SDK): Birim ve widget testleri.
- `flutter_lints` (`^6.0.0`): `analysis_options.yaml` üzerinden statik analiz kuralları.
- **SQL Test Ortamı (`supabase/tests/package.json`):** `@electric-sql/pglite` (`0.5.8`) — PostgreSQL şeması, RLS politikaları, RPC fonksiyonları ve migration betiklerinin Node.js üzerinden gerçek PostgreSQL davranışıyla test edilmesi.

---

## 4. Dizin ve Dosya Yapısı

```text
stok_traker/
├── lib/
│   ├── main.dart              # Uygulama giriş noktası, Hive/Supabase/Bildirim başlatma, MaterialApp & ThemeData
│   ├── domain.dart            # Product, StockEvent, Inventory modelleri, tüketim/tahmin/değerleme mantığı, doğrulayıcılar
│   ├── store.dart             # AppStore (ChangeNotifier), Hive kalıcılığı, PBKDF2 kimlik doğrulama, sync kuyruğu, bildirim tetikleme
│   ├── ui.dart                # LoginPage, StockHome, 5 ana sekme, grafikler, filtreler ve tüm diyaloglar
│   ├── notifications.dart     # StockNotifications adaptörü (Android/iOS/Windows yerel bildirimleri)
│   └── export.dart            # Rapor tabloları, Excel (.xlsx) ve CSV (.csv) üretimi, formül enjeksiyon koruması
├── supabase/
│   ├── schema.sql             # Tablolar, indeksler, RLS politikaları, apply_operation & inventory_snapshot RPC'leri
│   ├── migrations/
│   │   └── 20260929_product_controls.sql  # Mevcut kurulumlar için kritik sınır, mesaj ve dondurma güncellemesi
│   └── tests/
│       ├── package.json       # PGlite test bağımlılığı
│       └── check.mjs          # Yetki, idempotency, çakışma, dondurma ve izolasyon SQL testleri
├── test/
│   ├── inventory_test.dart    # Domain, Store, PBKDF2, bildirim eşiği, CSV güvenliği ve arama geçmişi birim testleri
│   └── widget_test.dart       # 390px ve 1440px ekranlarda rol, dondurma ve tema widget testleri
├── android/                   # Android yapılandırması (bildirim izni, ic_stat_stock, internet izni, desugaring)
├── ios/                       # iOS yapılandırması (bildirim delegesi)
├── windows/                   # Windows masaüstü runner ve başlatma ayarları
├── web/                       # Web PWA manifest, index.html, ikonlar
├── agents/                    # Proje, mimari, tasarım ve agent yetkinlik dokümanları
├── config.example.json        # Supabase bağlantı şablonu (SUPABASE_URL, SUPABASE_ANON_KEY)
├── analysis_options.yaml      # flutter_lints statik analiz ayarları
├── pubspec.yaml               # Proje metadata ve paket tanımları
└── README.md                  # Kurulum, kullanım ve sürüm notları
```

---

## 5. Roller ve Yetkilendirme Matrisi

| İşlem / Yetki | Yönetici (`admin`) | Çalışan (`staff`) | Doğrulama Katmanı |
| :--- | :---: | :---: | :--- |
| Ürün görüntüleme & arama | ✅ | ✅ | UI + Store + RLS/RPC |
| Stok çıkışı (`out`) | ✅ (Dondurulmamışsa) | ✅ (Dondurulmamışsa) | UI + `AppStore.move` + `apply_operation` |
| Stok girişi (`in`) | ✅ (Dondurulmamışsa) | ❌ | UI + `AppStore.move` + `apply_operation` |
| Ürün ekleme / düzenleme (`create` / `edit`) | ✅ | ❌ | UI + `AppStore.saveProduct` + `apply_operation` |
| Maliyet, birim, kritik sınır, mesaj, dondurma | ✅ | ❌ | UI + `AppStore.saveProduct` + `apply_operation` |
| Rapor görüntüleme & Excel/CSV dışa aktarma | ✅ | ✅ | UI (`reportsPage`) |
| Yerel çalışan hesabı ekleme | ✅ (Yerel modda) | ❌ | UI + `AppStore.createAccount` |
| Örnek veri yükleme (`seedExample`) | ✅ (Boş yerel modda) | ❌ | UI + `AppStore.seedExample` |

> **Not:** Bulut modunda kullanıcı ve rol yönetimi Supabase Authentication + `public.profiles` tablosu üzerinden yapılır; uygulama içinden rol değiştirilemez.

---

## 6. Özellikler Kataloğu

- **Ürün ve Stok Yönetimi:** Ad, benzersiz stok kodu (SKU — büyük/küçük harf duyarsız), kategori, birim (`adet`, `kg`, `lt`, `gram` veya eski kayıtlardaki özel birimler), birim alış maliyeti, kritik sınır, yönetici mesajı ve dondurma durumu.
- **Kalıcı Hareket Geçmişi:** Kim, ne zaman, ne kadar, hangi işlem türü (`in`, `out`, `create`, `edit`) ve açıklama bilgisiyle aylık filtrelenebilir kayıt defteri.
- **Tüketim Ortalaması ve Tükenme Tahmini:** Son 30 gün (yeni ürünlerde ürün oluşturma tarihinden itibaren gözlenen gün sayısı, en az 1 gün) bazlı günlük ortalama tüketim ve tahmini stok tükenme tarihi (tüketim yoksa veya tahmin 100 yılı / 36.500 günü aşıyorsa tarih gizlenir).
- **Arama ve Filtreleme:** Ürün adı, SKU ve kategori bazlı anlık arama; Enter ile kullanıcıya özel son 8 aramayı kaydetme; `Tümü`, `Düşük stok`, `Dondurulanlar` filtreleri.
- **Grafikler:** Seçilen ay için gün sonu stok değeri çizgi grafiği ve en çok tüketilen ilk 5 ürün çubuk grafiği.
- **Raporlama ve Dışa Aktarma:** Seçilen aya ait açılış/kapanış stok değeri, giriş/çıkış/maliyet düzeltmesi toplamları; 4 sayfalı `.xlsx` (`Aylık Özet`, `Ürünler (Güncel)`, `Dönem Hareketleri`, `Dönem Tüketimi`) ve UTF-8 BOM + `;` ayraçlı, formül enjeksiyonu korumalı `.csv` çıktısı.
- **Düşük Stok Bildirimleri:** Uygulama içi rozet ve uyarı bandı + izin verildiğinde native cihaz bildirimi. Ürün eşiği geçip tekrar yükselene kadar aynı ürün için tekrar bildirim gönderilmez.

---

## 7. Doğrulama, Test ve Derleme Komutları

```powershell
# Statik kod analizi
flutter analyze

# Tüm Flutter birim ve widget testleri (16 test)
flutter test

# Web release derlemesi
flutter build web --release

# Yerel modda çalıştırma
flutter run -d chrome

# Bulut (Supabase) modunda çalıştırma
flutter run -d chrome --dart-define-from-file=config.json

# Supabase SQL / RPC / RLS testleri (PGlite)
Push-Location supabase/tests
npm ci
npm test
Pop-Location
```

---

## 8. Bilinen Sınırlar ve Platform Notları

- **Yerel Güvenlik Sınırı:** Yerel Hive dosyaları şifreli değildir; yerel rol sistemi cihaz dosya sistemine erişebilen bir saldırgana karşı güvenlik sınırı oluşturmaz. Gerçek çok kullanıcılı güvenlik bulut modunda sunucu (RLS + RPC) tarafından sağlanır.
- **Çevrimdışı Süre ve Gecikmiş İşlemler:** Bulut modunda ilk giriş çevrimiçi olmalıdır. Aynı cihazda son başarılı çevrimiçi girişten itibaren **7 gün** boyunca çevrimdışı giriş yapılabilir. Çevrimdışı yapılan hareketlerin sunucu tarihçesindeki `at` alanı sunucunun kabul zamanıdır; cihaz saati `deviceAt` alanında korunur.
- **Web Platformu:** Veriler tarayıcının IndexedDB alanında tutulur. Tarayıcı verileri temizlenirse yerel kayıtlar silinir. Web'de işletim sistemi bildirimi yerine uygulama içi uyarılar kullanılır ve ağsız ilk sayfa açılışı desteklenmez.
- **Arka Plan Senkronizasyonu:** Uygulama kapalıyken arka plan sync veya push servisi çalışmaz; senkronizasyon uygulama açıkken (30 saniyede bir, uygulamaya dönüşte, yerel kayıt sonrasında ve manuel tetiklemede) gerçekleşir.
- **Android İmza:** Android release yapılandırması Flutter varsayılan debug anahtarını kullanır; mağaza yayını öncesinde kendi keystore imzanız yapılandırılmalıdır.

## 9. Ticari ürün hedefi (plan)
Mevcut kapsam stok yönetimidir; satış, KDV, cari ve muhasebe kapsam dışıdır. Ticari sürüm için çalışma alanı açılışı, üyelik yönetimi, abonelik, güvenli cihaz önbelleği, yedekleme ve destek önceliklidir. Fiyat, ödeme sağlayıcısı ve lisans politikası henüz kararlaştırılmadı. Yerel mod korunur; ticari kullanım koşulları ayrıca belirlenir.

## 10. Kanıt sınırı
Yukarıdaki sürüm, SDK ve test sonuçları yüklenen kaynak dokümanın beyanıdır; bu revizyonda repo veya çalışan sistem incelenmedi. Yeni hedefler tamamlanmış özellik değildir. `tasks.md` ve `progress.md` ayrımı korunur.
