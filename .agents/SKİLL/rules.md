# Stok Pilot — Geliştirme Kuralları (`rules.md`)

Bu doküman, `stok_pilot` (`stok_traker`) projesi üzerinde çalışacak AI agent'ların veya geliştiricilerin uyması gereken mimari kuralları, kodlama standartlarını, güvenli değişiklik prosedürlerini ve doğrulama adımlarını tanımlar.

---

## 1. Temel Kurallar ve Değişmezler (Invariants)

Bu projede kod üretirken veya düzenlerken aşağıdaki iş ve güvenlik kuralları **kesinlikle** ihlal edilmemelidir:

1. **Alış Maliyeti Odaklılık:** Satış fiyatı, ciro, KDV veya kâr/zarar alanı eklemeyin. Tüm değerlemeler TL alış maliyeti (`cost`) üzerindendir.
2. **Defter (Ledger) Bütünlüğü:** Ürün silme veya geçmiş `StockEvent` kaydını silme/güncelleme özelliği eklemeyin. Düzeltmeler yalnızca yeni hareket (`in`, `out`, `edit`) oluşturarak yapılır.
3. **Çift Katmanlı Yetki Kontrolü:** Bir işlem yetkisi (`isAdmin`, `isFrozen`, `outgoing` kontrolü) UI'da gizlense bile **mutlaka** `lib/store.dart` (`AppStore`) içinde ve bulut tarafında `supabase/schema.sql` (`apply_operation`) içinde tekrar doğrulanmalıdır.
4. **Atomik Durum Mutasyonu:** `lib/store.dart` içinde `products`, `events` veya `pending` listelerini değiştiren her yeni metot `_mutate(() async { ... })` sarmalayıcısını kullanmalıdır. Böylece hata anında `_read()` ile otomatik rollback sağlanır, `_save()` ile tek Hive kaydına yazılır ve `checkAlerts()` + `sync()` tetiklenir.
5. **Birim Değişikliği Koruması:** Mevcut stoğu sıfırdan farklı (`quantity != 0`) olan bir ürünün `unit` alanı değiştirilemez; otomatik birim dönüşümü yapılmaz.
6. **Türkçe Arayüz ve Hata Mesajları:** Tüm UI metinleri, doğrulama hataları (`StateError`), bildirimler ve Excel/CSV başlıkları Türkçe olmalıdır.

---

## 2. Kodlama Standartları ve Proje Kalıpları

### 2.1. Modül Sorumluluk Sınırları
- **`lib/domain.dart`:** Saf Dart olmalı; `flutter/material.dart`, `hive_flutter` veya `supabase_flutter` import **etmemelidir**. Tüm hesaplamalar (`Inventory`) yan etkisiz olmalıdır.
- **`lib/store.dart`:** İş kuralları, Hive kalıcılığı, kriptografi, sync kuyruğu ve bildirim orkestrasyonu burada tutulur. UI widget'ı veya `BuildContext` referansı almamalıdır.
- **`lib/ui.dart`:** Sadece sunum ve kullanıcı etkileşimi yer alır. Sayısal kullanıcı girdileri her zaman `parseNumber(text)` ile (virgül/nokta uyumlu) okunmalıdır.
- **`lib/export.dart`:** Rapor tablosu üretimi ve dosya kaydetme mantığı burada kalmalıdır.

### 2.2. UI ve Diyalog Kalıpları
- **Diyalog Açma:** `showDialog` yerine her zaman `managedDialog` kullanın (`await route.completed` sayesinde diyalog kapanmadan `TextEditingController.dispose()` çağrılmasının önüne geçilir).
- **Eylem Çalıştırma:** Hata yakalayıp kullanıcıya `SnackBar` göstermek için `runAction(context, () async { ... }, success: ...)` yardımcısını kullanın.
- **Canlı Ürün Diyalogları:** Ürün bilgisini veya işlem durumunu gösteren diyaloglarda (`details`, `movementDialog` gibi) `ListenableBuilder(listenable: s, ...)` kullanarak arka plan senkronizasyonunda gelen `isFrozen` veya `adminMessage` değişikliklerinin açık pencereye anında yansımasını sağlayın.
- **Responsive Tasarım:** Ekranları `390px` (mobil) ve `1440px` (masaüstü) genişliklerinde taşma (`RenderFlex overflow`) olmayacak şekilde `LayoutBuilder`, `Wrap`, `ConstrainedBox` ve `SingleChildScrollView` ile kurgulayın.

### 2.3. Güvenlik ve Dışa Aktarma Kalıpları
- **CSV Enjeksiyon Koruması:** `lib/export.dart` içindeki `safeCell` fonksiyonunu atlamayın; `=`, `+`, `@`, `-` (önde boşluk olsa bile) karakterleriyle başlayan metinler `'` ile kaçırılmalıdır.
- **Parola ve Anahtarlar:** Yerel parolalar her zaman `AppStore.passwordHash` (PBKDF2-HMAC-SHA256, 210.000 tur, 16-byte tuz) ile özetlenmelidir. İstemci koduna veya `config.json` dosyasına **asla** Supabase `service_role` anahtarı konulmamalıdır.

---

## 3. Yeni Özellik Ekleme Prosedürü

Projeye yeni bir ürün alanı, iş kuralı veya hareket türü eklendiğinde şu sırayı izleyin:

1. **Domain (`lib/domain.dart`):**
   - `Product` veya `StockEvent` sınıfına alanı ekleyin.
   - `fromJson` içinde **geriye dönük uyumluluk** için varsayılan değer (`?? ''`, `?? false` vb.) sağlayın; eski Hive kayıtları çökmeden açılabilmelidir.
   - Gerekirse `validateProduct` / `validateMovement` veya `Inventory` hesaplamalarını güncelleyin.
2. **Store (`lib/store.dart`):**
   - `saveProduct`, `move` veya `applyServerControls` içinde iş kuralını ve rol kontrolünü uygulayın.
   - Düzenleme geçmişi için `StockEvent.note` özetini güncelleyin.
3. **UI (`lib/ui.dart`):**
   - Form alanını (`productDialog` / `movementDialog`), ürün kartını (`productTile`), masaüstü tablosunu (`DataTable`) ve detay penceresini (`details`) güncelleyin.
4. **Dışa Aktarma (`lib/export.dart`):**
   - Yeni alan raporlanabilir bir ürün/hareket niteliğiyse `reportTables` içindeki ilgili sayfa sütunlarına ekleyin.
5. **Veritabanı (`supabase/schema.sql` & `supabase/migrations/`):**
   - `schema.sql` içindeki `apply_operation` fonksiyonunu güncelleyin.
   - Mevcut kurulumlar için `supabase/migrations/YYYYMMDD_aciklama.sql` adıyla **idempotent** (`BEGIN; create or replace function ...; COMMIT;`) bir migration dosyası oluşturun.
   - Eski istemci sürümlerinin yeni alanları sessizce sıfırlamaması için `coalesce(product->'yeniAlan', existing.doc->'yeniAlan', varsayilan)` korumasını ekleyin.
6. **Testler:**
   - `test/inventory_test.dart`: Birim testleri ekleyin.
   - `test/widget_test.dart`: `390px` / `1440px` widget testleri ekleyin.
   - `supabase/tests/check.mjs`: PGlite SQL senaryosunu (yetki, eski istemci uyumluluğu, çakışma) ekleyin.

---

## 4. Supabase / PostgreSQL Geliştirme Kuralları

- Tüm yeni RPC fonksiyonları `SECURITY DEFINER` ve `SET search_path = ''` ile tanımlanmalıdır.
- Fonksiyon içinde `public.` şema ön ekini açıkça kullanın.
- `apply_operation` içinde çalışma alanı bazlı kilitlemeyi (`pg_advisory_xact_lock`) ve UUID idempotency kontrolünü koruyun.
- İstemciden gelen `actorId`, `actorName`, `valueDelta` ve sunucu zamanı (`at`) değerlerine **asla güvenmeyin**; aktörü `auth.uid()` + `public.profiles` üzerinden, maliyeti `public.products.doc` üzerinden, zamanı `clock_timestamp() at time zone 'UTC'` ile sunucuda belirleyin.
- Tablolara doğrudan `INSERT`/`UPDATE`/`DELETE` izni vermeyin (`REVOKE ALL`).

---

## 5. Doğrulama Kontrol Listesi (Her Değişiklik Sonrası)

Bir görevi tamamlamadan önce aşağıdaki komutların tamamının hatasız geçtiğini doğrulayın:

```powershell
# 1. Statik analiz (0 hata, 0 uyarı)
flutter analyze

# 2. Flutter birim ve widget testleri
flutter test

# 3. Supabase SQL / RLS / RPC testleri
Push-Location supabase/tests
try { npm test } finally { Pop-Location }

# 4. Web release derlemesi (UI/bağımlılık değişikliklerinde)
flutter build web --release
```

---

## 6. Kaçınılması Gereken Yaygın Hatalar

- ❌ `store.dart` içinde `_mutate` kullanmadan doğrudan `products.add(...)` + `_save()` yapmak (Hata anında rollback bozulur, `checkAlerts` ve `sync` atlanır).
- ❌ `ui.dart` içinde `showDialog` kullanıp hemen ardından `controller.dispose()` çağırmak (Kapanış animasyonu sırasında "used after being disposed" hatası verir; `managedDialog` kullanın).
- ❌ `supabase/schema.sql` değiştiğinde `supabase/migrations/` altına idempotent migration eklemeyi unutmak.
- ❌ `products` veya `stock_events` verisini PostgREST `.from(...).select()` ile çekmeye çalışmak (Varsayılan 1000 satır limitine takılır ve RLS tarafından engellenir; `inventory_snapshot` RPC'si kullanılmalıdır).
- ❌ `Navigator` veya `BuildContext` işlemlerini `async` boşluk sonrası `context.mounted` kontrolü olmadan çağırmak.

## 7. Değişiklik yönetimi
`design.md` değiştirilemez; tasarım çelişkisini kullanıcıya bildir. Küçük kapsamlı değişiklik, geriye uyum, migration ve regresyon testi zorunludur. Üretim dağıtımı, veri silme ve ücretli hizmet açma onay gerektirir. Çalıştırılmayan testleri başarılı gösterme. Mevcut RPC'lerin SECURITY DEFINER kullanımını koru; yeni fonksiyonlarda ayrıcalık gereksinimini incele, EXECUTE yetkisini PUBLIC ve anon rollerinden kaldır ve yalnız gerekli role ver.
