# Stok Pilot — Sistem Mimarisi (`architecture.md`)

## 1. Mimari Yaklaşım

Stok Pilot, **Offline-First (Çevrimdışı Öncelikli)** ve **Event-Sourced / Ledger (Hareket Defteri) Tabanlı** bir mimari kullanır. Ürün miktarları doğrudan bir sayaç olarak güncellenmek yerine, yerel tarafta `StockEvent` kayıtlarının toplamı (`fold`) üzerinden türetilir; bulut tarafında ise eşzamanlılık güvenliği için `products.quantity` sütunu ile `stock_events` defteri tek bir PostgreSQL atomik işlemi (`apply_operation`) içinde güncellenir.

```text
┌────────────────────────────────────────────────────────────────────┐
│                        Sunum Katmanı (UI)                          │
│         lib/main.dart (StockApp)  •  lib/ui.dart (StockHome)       │
└───────────────────────────────┬────────────────────────────────────┘
                                │ ListenableBuilder / Actions
┌───────────────────────────────▼────────────────────────────────────┐
│                  Durum & Orkestrasyon Katmanı                      │
│                lib/store.dart (AppStore : ChangeNotifier)          │
├─────────────────┬───────────────────────┬──────────────────────────┤
│  Domain Katmanı │    Altyapı Katmanı    │      Kalıcılık Katmanı   │
│  lib/domain.dart│ lib/notifications.dart│      Hive Box (Local)    │
│  - Product      │ lib/export.dart       │  stok_local / stok_cloud │
│  - StockEvent   │                       │                          │
│  - Inventory    │                       │                          │
└─────────────────┴───────────────────────┴──────────┬───────────────┘
                                                     │ RPC (HTTPS)
┌────────────────────────────────────────────────────▼───────────────┐
│                   Bulut Katmanı (Supabase / PostgreSQL)            │
│   supabase/schema.sql: RLS + pg_advisory_xact_lock + RPC           │
│   - apply_operation(jsonb)     - inventory_snapshot()              │
└────────────────────────────────────────────────────────────────────┘
```

---

## 2. Katmanlı Kod Yapısı

### 2.1. Giriş ve Tema Katmanı (`lib/main.dart`)
- `main()`: `WidgetsFlutterBinding.ensureInitialized()` sonrası `Hive.initFlutter()` çağrılır. `cloudUrl` ve `cloudKey` birbirinden bağımsız tanımlanmışsa `StateError` fırlatılır; ikisi de mevcutsa `Supabase.initialize` çalıştırılır.
- Hive kutusu moda göre izole edilir:
  - Bulut modu: `'stok_cloud_${Uri.parse(cloudUrl).host.replaceAll('.', '_')}'`
  - Yerel modu: `'stok_local'`
- `StockNotifications.init()` hata fırlatsa bile uygulama çökmez (`try/catch`), bildirimler olmadan çalışmaya devam eder.
- Başlatma sırasında kritik bir hata olursa verilerin silinmediğini belirten kurtarma ekranı (`SelectableText`) gösterilir.
- `StockApp`: `ListenableBuilder` ile `AppStore` dinlenir; `store.user == null` ise `LoginPage`, aksi halde `StockHome` render edilir.

### 2.2. Domain Katmanı (`lib/domain.dart`)
Saf Dart iş mantığıdır; Flutter veya dış I/O bağımlılığı içermez.
- **`Product`:** `id`, `name`, `sku`, `category`, `unit`, `cost`, `threshold`, `createdAt`, `revision` (opsiyonel optimistic lock kimliği), `adminMessage` (varsayılan `''`), `isFrozen` (varsayılan `false`). Eski JSON kayıtlarında `adminMessage` ve `isFrozen` yoksa güvenli varsayılanlarla açılır.
- **`StockEvent`:** `id`, `productId`, `productName`, `actorId`, `actorName`, `kind` (`'create'`, `'edit'`, `'in'`, `'out'`), `note`, `delta` (miktar değişimi), `valueDelta` (TL değer değişimi), `at` (UTC ISO8601).
- **`Inventory`:** `products` ve `events` listelerini alır ve tüm hesaplamaları yan etkisiz (pure) şekilde yapar:
  - `quantity(id)`: İlgili ürüne ait tüm `StockEvent.delta` değerlerinin toplamı.
  - `totalValue`: Tüm ürünler için `quantity(p.id) * p.cost` toplamı.
  - `lowStock`: `quantity(p.id) <= p.threshold` koşulunu sağlayan ürünler.
  - `during(start, end)`: `[start, end)` yarı açık aralığındaki hareketler.
  - `consumption(id, start, end)`: Aralıktaki `kind == 'out'` hareketlerinin `-delta` toplamı.
  - `averageDaily(p, now)`: Son 30 gün (ürün daha yeniyse `p.createdAt` ile `now` arası, minimum 1.0 gün) üzerinden günlük ortalama tüketim.
  - `depletion(p, now)`: Mevcut stok `<= 0` ise `now`; tüketim `<= 0` veya tahmini gün `> 36500` (100 yıl) veya sonsuz ise `null`; aksi halde `now + ceil(quantity / avg)` gün.
  - `valueAt(end)`: `e.at.isBefore(end)` olan tüm hareketlerin `valueDelta` toplamı.
- **Doğrulayıcılar:** `validateProduct(Product)` ve `validateMovement(amount, available, outgoing)` geçersiz girişlerde `StateError` fırlatır.

### 2.3. Durum Yönetimi ve Kalıcılık Katmanı (`lib/store.dart`)
`AppStore extends ChangeNotifier` uygulamanın tek doğruluk kaynağıdır (Single Source of Truth).

#### Hive Anahtar Şeması
| Anahtar | İçerik |
| :--- | :--- |
| `inventory` (Yerel) / `cloud_<workspaceId>` (Bulut) | `{ "products": [...], "events": [...], "pending": [...] }` tek atomik JSON kaydı |
| `accounts` | Yerel kullanıcı hesapları listesi (`id`, `name`, `email`, `role`, `salt`, `hash`) |
| `cached_<email>` | Bulut modunda son çevrimiçi girişin çevrimdışı doğrulama önbelleği (`verifiedAt` dahil) |
| `dark` | Koyu tema tercihi (`bool`) |
| `notifications` | Bildirim tercihi (`bool`) |
| `search_<userId>` | Kullanıcıya özel son 8 arama terimi (`List<String>`) |
| `alert_<stateKey>_<productId>` | Ürün bazlı düşük stok bildiriminin gönderilip gönderilmediği (`bool`) |
| `rejected_<stateKey>_<microseconds>` | Çakışma sonrası iptal edilen bekleyen işlemlerin denetim arşivi |

#### Atomik Mutasyon Deseni (`_mutate`)
Tüm veri değiştiren işlemler (`saveProduct`, `move`, `seedExample`) `_mutate` sarmalayıcısından geçer:
1. Oturum (`user != null`) ve kilit (`!busy`) kontrolü yapar.
2. `busy = true` yapıp UI'ı bilgilendirir.
3. İşlemi çalıştırır ve `_save()` ile Hive'a tek kayıtta yazar.
4. Hata olursa `_read()` ile bellek durumunu son kaydedilmiş Hive durumuna geri sarar (`rollback`) ve hatayı yeniden fırlatır.
5. `finally` bloğunda `busy = false` yapar.
6. Başarı sonrası `checkAlerts()` çağırır; bulut modu aktifse `unawaited(sync())` tetikler.

---

## 3. Güvenlik Mimarisi

### 3.1. İstemci Tarafı Kimlik Doğrulama
- **Parola Özetleme (`AppStore.passwordHash`):** `package:cryptography` üzerinden **PBKDF2-HMAC-SHA256**, **210.000 iterasyon**, **256-bit** anahtar uzunluğu ve kullanıcı başına **16 byte** rastgele tuz (`SecretKeyData.random(length: 16)`) kullanılır.
- **İlk Kurulum:** Yerel modda `accounts` boşsa (`firstRun == true`) ilk oluşturulan hesap otomatik olarak `admin` rolü alır. Sonraki hesapları yalnızca `admin` oluşturabilir ve varsayılan rol `staff` olur.
- **Bulut Çevrimdışı Giriş:** Çevrimiçi giriş başarılı olduğunda `cached_<email>` kaydı oluşturulur ve `verifiedAt` UTC zaman damgası yazılır. Çevrimdışı girişte parola bu önbelleğe karşı doğrulanır ve `now.difference(verifiedAt).inDays >= 7` ise erişim reddedilir.

### 3.2. Sunucu Tarafı Güvenlik (Supabase PostgreSQL)
- **RLS ve Doğrudan Erişim Kısıtı:**
  - `workspaces`, `profiles`, `products`, `stock_events` tablolarının tamamında Row Level Security (RLS) etkindir.
  - `anon` ve `authenticated` rollerinden tüm tablo yazma/okuma yetkileri `REVOKE ALL` ile alınmıştır; yalnızca `profiles` tablosunda `own_profile` politikası (`id = (select auth.uid())`) ile `SELECT` izni vardır.
- **Yetkili RPC Fonksiyonları:**
  - `apply_operation(jsonb)` ve `inventory_snapshot()` fonksiyonları `SECURITY DEFINER` ve `SET search_path = ''` ile tanımlanmıştır.
  - Sunucu aktör kimliğini (`member.id`), adını (`member.name`), rolünü (`member.role`) ve çalışma alanını (`member.workspace_id`) istemciden gelen JSON'dan değil, doğrudan `auth.uid()` üzerinden `public.profiles` (`active = true`) sorgusundan alır.
  - Stok hareketlerinde `valueDelta` istemciye güvenilmeden sunucudaki `products.doc->>'cost'` değeriyle yeniden hesaplanır.

---

## 4. Senkronizasyon ve Çakışma Çözümü Mekanizması

### 4.1. Tetikleyiciler
Bulut modunda (`cloudEnabled == true`) senkronizasyon şu durumlarda çalışır:
- Giriş yapıldığında hemen ve ardından her **30 saniyede bir** (`Timer.periodic`).
- Uygulama ön plana döndüğünde (`WidgetsBindingObserver.didChangeAppLifecycleState` → `AppLifecycleState.resumed`).
- Her başarılı `_mutate` işlemi sonrasında.
- Kullanıcı arayüzünden manuel "Senkronize et" butonuna basıldığında.

### 4.2. `AppStore.sync()` Adımları
1. **Oturum ve Üyelik Doğrulaması:** `client.auth.currentUser?.id == user!['id']` kontrolü yapılır; `profiles` tablosundan `active == true` ve `workspace_id` eşleşmesi doğrulanır; güncel rol (`user!['role']`) güncellenir.
2. **Önce Kısıtlamaları Çekme (`applyServerControls`):** Kuyruk (`pending`) gönderilmeden önce `inventory_snapshot()` çağrılır. Sunucudaki güncel `isFrozen` ve `adminMessage` alanları yerel ürünlere uygulanır (admin'in henüz gönderilmemiş kendi ürün düzenlemesi hariç). Böylece kuyrukta reddedilecek bir işlem olsa bile çalışan, güncel dondurma ve admin mesajını anında görür.
3. **Kuyruk Gönderimi (`pending`):**
   - Kuyruktaki her işlemin `actorId` alanı aktif kullanıcıyla eşleşmelidir; başka kullanıcının bekleyen işlemi varsa gönderim durdurulur.
   - Her işlem `apply_operation` RPC'sine `20 saniye` timeout ile gönderilir. Başarılı olan işlem `pending` listesinden silinir ve Hive'a kaydedilir.
4. **Tam Anlık Görüntü Alma (`inventory_snapshot`):**
   - PostgREST varsayılan 1000 satır limitine takılmamak için tek bir RPC ile tüm çalışma alanının `products` ve `events` verisi çekilir, yerel durum güncellenir ve Hive'a yazılır.

### 4.3. Sunucu İşlem Garantileri (`apply_operation`)
- **Eşzamanlılık Kilidi:** `pg_advisory_xact_lock(hashtextextended(member.workspace_id::text, 0))` ile çalışma alanı bazında işlem sıraya konur; paralel isteklerin eksi stok yarışına (race condition) girmesi engellenir.
- **Idempotency (Tekrar Gönderim Güvenliği):** Her işlem benzersiz bir UUID (`eid`) taşır. `stock_events` tablosunda `(workspace_id, id, actor_id)` zaten varsa fonksiyon sessizce `return` eder; ağ kopması nedeniyle HTTP cevabı kaybolsa bile mükerrer stok hareketi oluşmaz.
- **Optimistic Locking (Sürüm Çakışması):** Ürün düzenlemelerinde `existing.doc->>'revision'` ile `operation->>'expectedRevision'` karşılaştırılır. Farklıysa hata fırlatılır ve işlem kuyrukta kalır.
- **Geriye Dönük İstemci Uyumluluğu:** `isFrozen` veya `adminMessage` alanlarını göndermeyen eski bir admin istemcisi düzenleme yaptığında, sunucu `coalesce(product->'isFrozen', existing.doc->'isFrozen', 'false'::jsonb)` ile mevcut kilidi ve mesajı korur.
- **Çakışma Çözümü (`useServerSnapshot`):** Kullanıcı Ayarlar ekranından *"Bekleyenleri iptal et ve sunucu verisini al"* seçeneğini onayladığında, mevcut `pending` listesi `rejected_<stateKey>_<micros>` anahtarına yedeklenir, `pending` temizlenir ve sunucu anlık görüntüsü yerel verinin yerini alır.

---

## 5. Raporlama, Dışa Aktarma ve Bildirim Altyapısı

### 5.1. Rapor ve Dışa Aktarma (`lib/export.dart`)
- `reportTables(inventory, month)` seçilen ay için 4 tablo üretir:
  1. `Aylık Özet`
  2. `Ürünler (Güncel)` (İşlem durumu ve Yönetici mesajı dahil)
  3. `Dönem Hareketleri`
  4. `Dönem Tüketimi`
- **Excel (`.xlsx`):** `excel` paketiyle her tablo ayrı çalışma sayfasına yazılır, başlık satırı kalın (`bold: true`) yapılır, sütun genişliği `24` olarak ayarlanır ve varsayılan `Sheet1` silinir.
- **CSV (`.csv`):** UTF-8 BOM (`\uFEFF`) ile başlar, alan ayırıcısı `;`, satır sonu `\r\n` ve metin tırnaklama `"` şeklindedir. `safeCell` fonksiyonu `=`, `+`, `@`, `-` (öncesinde boşluk olsa bile) ile başlayan metinlerin başına tek tırnak (`'`) ekleyerek **CSV Formül Enjeksiyonunu** önler.
- Dosya kaydetme `FileSaver.instance.saveAs` ile platforma uygun şekilde yapılır.

### 5.2. Bildirim Adaptörü (`lib/notifications.dart`)
- Web'de (`kIsWeb`) işletim sistemi bildirimi başlatılmaz.
- Android (`ic_stat_stock`, kanal `low_stock` / Yüksek Öncelik), iOS (`DarwinInitializationSettings`, izinler `enableNotifications` sırasında istenir) ve Windows (`com.stokpilot.app`) desteklenir.
- Bildirim ID'si ürün UUID'sinden deterministik pozitif 31-bit hash ile üretilir (`((h * 31) + c) & 0x7fffffff`), böylece uygulama yeniden başlatılsa bile aynı ürün için tutarlı ID kullanılır.
- `AppStore.checkAlerts()` ürün eşik altına düştüğünde yalnızca `alert_<stateKey>_<productId>` bayrağı `false` ise bildirim gönderir ve bayrağı `true` yapar; stok eşiğin üstüne çıktığında bayrağı sıfırlar.

---

## 6. Test Mimarisi

1. **Birim Testleri (`test/inventory_test.dart`):** Geçici dizinde gerçek `Hive` kutusu ve `FakeNotifications` ile çalışır. Defter kalıcılığı, yeniden değerleme, geçersiz hareket reddi, rol yetkileri, dondurma/mesaj, eski kayıt uyumluluğu, uzaktan kontrol senkronu (`applyServerControls`), PBKDF2 parola doğrulama, eşik bildirim tekrar önleme, ay sınırları, tükenme tahmini, CSV formül enjeksiyonu ve kullanıcı bazlı arama geçmişini test eder.
2. **Widget Testleri (`test/widget_test.dart`):** `390x900` (mobil) ve `1440x1100`/`1440x900` (masaüstü) ekran boyutlarında ve hem açık hem koyu temada; ilk kurulum formunu, çalışan rolü kısıtlamalarını, açık diyalogun uzaktan dondurma ve koyu tema değişimine canlı tepkisini ve admin ürün formunu doğrular.
3. **SQL Testleri (`supabase/tests/check.mjs`):** PGlite üzerinde `schema.sql` ve `migrations/20260929_product_controls.sql` (idempotency kontrolü için iki kez) çalıştırılarak; idempotent tekrar gönderim, çalışan giriş yasağı, sunucu aktör/maliyet zorunluluğu, doğrudan tablo yazma reddi, yetersiz stok atomik reddi, sürüm çakışması, birim koruma, dondurma, eski istemci koruması, çalışma alanı izolasyonu ve üyelik iptalini doğrular.

## 7. Ticari ölçekleme planı (öneri)
- Mevcut Flutter/AppStore/Hive ve Supabase RPC akışını koru. NestJS, Prisma, Riverpod veya Drift geçişi zorunlu değildir; ölçüm ve ADR olmadan ekleme.
- Tam snapshot büyümesini, workspace kilit beklemesini, Hive yazma süresini ve bellek kullanımını ölç. Artımlı sync ancak cursor, tutarlı snapshot, replay ve eski istemci uyumluluğu testleriyle tasarlanır.
- Yerel cache güvenliği, kullanıcı değişimi ve çevrimdışı yetki iptali için ayrı tehdit modeli oluştur. Sunucu her gönderimde güncel yetkiyi kontrol eder.
- Abonelik ve üyelik yönetimi için ayrı güvenilir sunucu fonksiyonları önerilir; stok RPC sözleşmesi korunur. Ödeme sağlayıcısı sırları istemciye verilmez.
- PostgreSQL NUMERIC ve Dart kesin ondalık temsilini değerlendirmek için önce mevcut veri tipleri ve yuvarlama davranışını incele; dönüşüm migration ve ledger mutabakatı gerektirir.
