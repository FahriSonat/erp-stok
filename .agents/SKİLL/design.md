# Stok Pilot — Tasarım ve Kullanıcı Deneyimi Sistemi (`design.md`)

## 1. Tasarım Felsefesi

Stok Pilot arayüzü, **Material 3** tasarım ilkeleri üzerine inşa edilmiş, yüksek veri yoğunluğuna sahip ancak göz yormayan, profesyonel bir **operasyonel yönetim paneli (dashboard)** estetiğine sahiptir. Gereksiz görsel gürültüden arındırılmış düz kart yüzeyleri, belirgin tipografik hiyerarşi ve net anlamsal durum renkleri (teal / amber-turuncu / kırmızı) kullanılır.

---

## 2. Renk Paleti ve Tema Sistemi (`lib/main.dart`)

Uygulama kalıcı **Açık (Light)** ve **Koyu (Dark)** tema modlarını destekler (`store.dark`). Renk şeması `ColorScheme.fromSeed` ile oluşturulur.

### 2.1. Ana ve Yüzey Renkleri

| Token / Kullanım | Açık Tema (Light) | Koyu Tema (Dark) |
| :--- | :--- | :--- |
| **Seed Color** | `#087F70` | `#087F70` |
| **Primary (Ana Vurgu)** | `#087F70` | `#6AD6BD` |
| **Surface (Kart / Üst Bar)** | `#FFFFFF` (`Colors.white`) | `#182321` |
| **Scaffold Background** | `#F5F7F6` | `#101917` |
| **Kart Kenarlığı (`outlineVariant`)** | `%50` opaklıkta ince kenarlık (`elevation: 0`) | `%50` opaklıkta ince kenarlık (`elevation: 0`) |

### 2.2. Anlamsal (Semantic) Durum Renkleri (`lib/ui.dart`)

| Durum | Renk / Kod | Kullanım Yeri |
| :--- | :--- | :--- |
| **Yeterli Stok / Stok Girişi** | `Colors.teal` (arka plan `%10` opaklık) | Durum çipi (`Yeterli`), giriş ikonu (`south_west`), `+` miktar metni |
| **Düşük / Kritik Stok** | `Colors.orange`, `#BE8228`, `#BC7B20`, `#F5B95B` (`%15` opaklık) | Uyarı bandı, `Kritik stok` çipi, `productTile` sağ miktar vurgusu |
| **Stok Çıkışı** | `Colors.orange` (arka plan `%10` opaklık) | Çıkış ikonu (`north_east`), `-` miktar metni |
| **Dondurulmuş Ürün** | `Colors.red` (arka plan `%10–%12` opaklık) | `⛔ Donduruldu` çipi, `productNotice` uyarı kutusu ve kalın kırmızı başlık |
| **Yönetici Mesajı** | `Colors.amber` (arka plan `%12` opaklık) | Dondurulmamış ama mesaj içeren ürünlerde `productNotice` kutusu |

---

## 3. Tipografi ve Bileşen Stilleri

- **Yazı Tipi Ailesi:** `'Segoe UI'` (tüm temada varsayılan `fontFamily`).
- **Metin Hiyerarşisi:**
  - `headlineLarge`: `32px`, `FontWeight.w800`, `letterSpacing: -1` — Sayfa ana başlıkları (`Genel bakış`, `Ürünler`, vb.) ve giriş ekranı başlığı.
  - `headlineSmall`: `FontWeight.w700`.
  - `titleMedium`: `FontWeight.w600` — Panel başlıkları, ay seçici, kullanıcı adı.
  - `bodyMedium`: `onSurface` `%85` opaklık.
  - **KPI Metrik Rakamları:** `29px`, `FontWeight.w800`, `letterSpacing: -0.8`, taşmayı önlemek için `FittedBox` içinde sarılı.
- **Bileşen Geometrisi:**
  - **Kartlar (`CardThemeData`):** `elevation: 0`, `borderRadius: 20px`, `outlineVariant` %50 kenarlık, panel içi dolgu `24px`, metrik kart içi dolgu `22px`.
  - **Form Alanları (`InputDecorationTheme`):** `filled: true`, `fillColor: scheme.surface`, `OutlineInputBorder` `borderRadius: 12px`.
  - **Birincil Düğmeler (`FilledButtonThemeData`):** `padding: horizontal 22, vertical 18`, `borderRadius: 12px`.
- **Marka Logosu (`Brand`):** `180px` genişlikte `FittedBox(scaleDown)` içinde `primary` renkli `13px` yuvarlatılmış kare (`Icons.layers_rounded`) + kalın `stok` (`24px`, `w800`) ve `primary` renkli `pilot` (`24px`).

---

## 4. Duyarlı (Responsive) Yerleşim ve Kırılım Noktaları

Uygulama hem dar mobil ekranlarda (`390px`) hem geniş masaüstü ekranlarda (`1440px`) taşma olmadan çalışacak şekilde tasarlanmıştır:

| Ekran Genişliği / Kırılım | Davranış |
| :--- | :--- |
| **`width >= 1000px` (Geniş Ekran)** | Sol tarafta `236px` sabit yan menü (`ÇALIŞMA ALANI`, 5 sekme, altta kullanıcı adı/rolü ve `Çıkış yap`). Üst barda `Çalışma alanım` başlığı, güncel tarih, tema ve bildirim butonları. İçerik dolgusu `36px`. |
| **`width < 1000px` (Mobil / Tablet)** | Yan menü gizlenir; altta Material 3 `NavigationBar` gösterilir. Üst barda sol tarafta `Brand` logosu yer alır. İçerik dolgusu `20px`. |
| **İçerik Maksimum Genişliği** | Ana içerik alanı `ConstrainedBox(maxWidth: 1450)` ile ortalanır. Giriş ekranı `maxWidth: 460` ile sınırlanır. |
| **KPI Metrik Izgarası (`metrics`)** | `maxWidth > 1000`: **4 sütun**; `maxWidth > 450`: **2 sütun**; `<= 450`: **1 sütun** (`Wrap`, `spacing: 16`, `runSpacing: 16`). |
| **Bölünmüş Panel (`split`)** | `maxWidth > 800`: **3:2 oranlı `Row`** (`20px` boşluk); `<= 800`: dikey `Column`. |
| **Ürün Listesi (`productsPage`)** | `maxWidth < 650`: Mobil uyumlu `ListTile` listesi (`productTile`); `>= 650`: Yatay kaydırılabilir tam genişlikli `DataTable` (`ÜRÜN`, `STOK`, `MALİYET`, `DURUM`, `KRİTİK SINIR`, `YÖNETİCİ MESAJI`, işlem butonu). |

---

## 5. Ekranlar ve Bilgi Mimarisi

### 5.1. Giriş ve İlk Kurulum (`LoginPage`)
- İlk çalıştırmada (`firstRun == true`, yerel modda kayıtlı hesap yokken): *"Her şey kontrolünüzde."* başlığı ile Ad soyad, E-posta ve Parola alanları sunulur; ilk yönetici hesabı oluşturulup otomatik giriş yapılır.
- Sonraki girişlerde: *"Tekrar hoş geldiniz."* başlığı ile E-posta ve Parola alanları gösterilir.
- Bulut modunda `Çevrimdışı giriş` onay kutusu görünür (son 7 gün kuralı alt metinle açıklanır).

### 5.2. Ana Çerçeve (`StockHome`)
5 ana sekmeden oluşur:
1. **Genel bakış (`Icons.grid_view_rounded`):**
   - 4 KPI kartı: *Toplam stok değeri*, *Ürün çeşidi*, *Düşük stok*, *Bu ay hareket*.
   - Düşük stok varsa amber uyarı bandı ve doğrudan `Ürünler > Düşük stok` filtresine yönlendiren `İncele` butonu.
   - Yan yana/alt alta *Stok değeri* çizgi grafiği ve *En çok tüketilenler* çubuk grafiği.
   - *Son hareketler* (son 5) ve *Son eklenen ürünler* (son 5).
   - Boş yerel çalışma alanında admin için *Örnek ürünlerle keşfet* butonu.
2. **Ürünler (`Icons.inventory_2_outlined`):**
   - Anlık arama çubuğu (ad, stok kodu, kategori) + temizleme ikonu.
   - Enter ile kaydedilen kullanıcıya özel son 8 arama (`ActionChip` listesi + geçmişi temizle).
   - Durum filtreleri (`ChoiceChip`): `Tümü`, `Düşük stok`, `Dondurulanlar`.
   - Mobil `productTile` veya masaüstü `DataTable`.
3. **Hareketler (`Icons.swap_horiz_rounded`):**
   - `monthPicker()` ile ay gezintisi (gelecek aya geçilemez).
   - Seçilen aya ait tüm hareketlerin ters kronolojik listesi (`eventList`).
4. **Raporlar (`Icons.bar_chart_rounded`):**
   - `monthPicker()`, `CSV indir` (`OutlinedButton`) ve `Excel indir` (`FilledButton`).
   - 4 aylık finansal KPI kartı: *Açılış değeri*, *Stok girişleri*, *Stok çıkışları*, *Kapanış değeri*.
   - Seçilen aya ait *Stok değeri zaman grafiği* ve *En çok tüketilen ürünler* grafiği.
   - *Tahmini stok tükenme tarihleri* listesi (günlük ortalama tüketim + tahmini tarih / *"Stok tükendi"* / *"Yeterli veri yok"*).
5. **Ayarlar (`Icons.settings_outlined`):**
   - *Tercihler:* Koyu tema anahtarı, Düşük stok bildirimleri anahtarı.
   - *Hesap ve çalışma alanı:* Aktif kullanıcı bilgisi, mod açıklaması, bulut modunda bekleyen işlem listesi + çakışma çözümü (*"Bekleyenleri iptal et ve sunucu verisini al"*), manuel senkronizasyon butonu, yerel modda admin için çalışan listesi + *Çalışan ekle* butonu, *Hesaptan çıkış yap*.

### 5.3. Alt Durum Çubuğu ve Üst Yükleme Göstergesi
- `store.busy == true` iken üst barın hemen altında `2px` yüksekliğinde `LinearProgressIndicator` gösterilir.
- Her sayfanın altında bulut/yerel ikonu, `syncMessage`, bekleyen işlem sayısı ve bulut modunda manuel sync ikonu yer alır.

---

## 6. Diyaloglar ve Etkileşim Tasarımı

- **`managedDialog`:** Tüm modal pencereler `DialogRoute` üzerinden açılır ve `await route.completed` ile kapanış animasyonu tamamlanana kadar beklenir (testlerde ve controller `dispose` işlemlerinde bellek/lifecycle hatasını önler).
- **Canlı Tepki (`ListenableBuilder`):** `details` ve `movementDialog` pencereleri `AppStore`'u dinler. Pencere açıkken arka planda `sync()` veya `applyServerControls` ile ürün dondurulursa veya yönetici mesajı güncellenirse açık pencere anında güncellenir, butonlar kilitlenir (`İşlemler donduruldu`) ve `⛔ STOK İŞLEMLERİ DONDURULDU` uyarısı görünür.
- **Ürün Formu (`productDialog`):** `420px` genişlikte modal. Stok birimi `DropdownButtonFormField<String>` ile (`adet`, `kg`, `lt`, `gram` + mevcut özel birim) seçilir; altında kritik sınırın bu birimle değerlendirileceği yardımcı metni bulunur. En altta `Stok işlemlerini dondur` `SwitchListTile` yer alır.
- **Stok Hareketi Diyaloğu (`movementDialog`):** `400px` genişlikte modal. Admin için `SegmentedButton<bool>` (`Stok girişi` / `Stok çıkışı`); çalışan için yalnızca sabit `Stok çıkışı` başlığı.
- **Hata ve Bildirim Geri Bildirimi:** Form içi doğrulama hataları kırmızı metinle diyalog içinde gösterilir; genel eylem sonuçları `ScaffoldMessenger` `SnackBar` ile iletilir (`Bad state: ` ön eki temizlenerek okunaklı Türkçe mesaj sunulur).

---

## 7. Veri Görselleştirme Tasarımı (`fl_chart`)

- **`valueChart` (Çizgi Grafik):**
  - Yükseklik `235px`, `minY: 0`, dikey ızgara kapalı, kenarlık yok.
  - Alt eksende seçilen ayın günleri (bugün veya ay sonuna kadar), sol eksende `NumberFormat.compact(locale: 'tr_TR')` ile kısaltılmış TL değerleri.
  - Eğrisiz (`isCurved: false`), `3px` kalınlıkta `primary` çizgi; altında `%22`'den `%1`'e dikey lineer gradyan dolgu.
  - Dokunma tooltip'i: `"{gün}. gün\n{TL tutar}"`.
- **`consumptionChart` (Çubuk Grafik):**
  - Yükseklik `150px`, en çok tüketilen ilk 5 ürün.
  - `28px` genişlikte, `5px` yuvarlatılmış çubuklar; sıralamaya göre azalan `primary` opaklığı (`1 - i * 0.13`).
  - Grafik altında her ürünün adı ve kendi biriminde toplam tüketimi listelenir.

---

## 8. Yerelleştirme ve Sayı Biçimlendirme (`tr_TR`)

- **Para Birimi:** `NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2)`
- **Sayılar:** `NumberFormat.decimalPattern('tr_TR')`
- **Ondalık Giriş Ayrıştırma (`parseNumber`):** Kullanıcı hem virgül (`,`) hem nokta (`.`) girebilir (`text.trim().replaceAll(',', '.')`).
- **Tarihler:** `dd MMM yyyy` (ör. `06 Ara 2026`), hareket saatleri `dd MMM HH:mm`, ay seçici `MMMM yyyy`.
