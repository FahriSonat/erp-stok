# Stok Pilot — Durum ve oturum devri
## Kaynak dokümanların bildirdiği mevcut durum
Sürüm 1.1.0+2; Flutter/Hive/Supabase, beş ekran, admin/staff, ledger, freeze, offline queue, Excel/CSV, bildirimler ve SQL testleri belgelenmiş. Web release ve 16 Flutter testi kaynakta doğrulanmış olarak belirtiliyor; bu oturumda tekrar çalıştırılmadı.
## Bu revizyon
Dört kaynak doküman ve önceki 16 dosya arşivi temel alındı. design.md byte düzeyinde korundu. project ve architecture mevcut içeriği koruyarak ticari planla genişletildi; skill kurallara ve agent rehberine taşındı. Eski genel SaaS varsayımları mevcut projeye dayatılmadı.
## Açık riskler
Şifresiz Hive, 7 günlük offline yetki penceresi, tam snapshot büyümesi, workspace kilidi, sayısal hassasiyet, Android debug imza, kapalı uygulamada sync yok, Web IndexedDB silinmesi. Bunların bir kısmı kaynakta belirtilen sınır, diğerleri inceleme hedefidir; doğrulanmış açık olarak sunulmaz.
## Sonraki görev
T01: gerçek repo ve schema.sql incelemesi. Test/build/üretim erişimi bu oturumda yok.
## Oturum kayıt şablonu
Tarih | Görev ID | Değişen dosyalar | Karar | Komut ve gerçek sonuç | Açık risk | Sonraki görev.

## Son Oturum Kaydı
- **Tarih:** 2026-12-14
- **Görev ID:** T01 / T02 (Proje kurulumu, kaynak kodların oluşturulması ve temel doğrulama)
- **Değişen / Oluşturulan Dosyalar:** `pubspec.yaml`, `analysis_options.yaml`, `config.example.json`, `README.md`, `lib/domain.dart`, `lib/notifications.dart`, `lib/export.dart`, `lib/store.dart`, `lib/ui.dart`, `lib/main.dart`, `supabase/schema.sql`, `supabase/migrations/20260929_product_controls.sql`, `supabase/tests/package.json`, `supabase/tests/check.mjs`, `test/inventory_test.dart`, `test/widget_test.dart`
- **Karar:** Tüm mimari ve tasarım kuralları (`design.md`, `rules.md`, `architecture.md`) korunarak proje sıfırdan oluşturuldu; `schema.sql` içinde PostgreSQL 13+ yerleşik `gen_random_uuid()` kullanıldığı için PGlite'ta bulunmayan `pgcrypto` uzantı satırı kaldırıldı.
- **Komut ve Gerçek Sonuç:**
  - `dart analyze` → `No issues found!` (exit code 0)
  - `flutter test` (`NO_PROXY=127.0.0.1,localhost`) → `9/9` test geçti (exit code 0)
  - `npm test` (`supabase/tests`) → `Tüm PGlite SQL/RLS/RPC testleri başarıyla geçti.` (exit code 0)
  - `flutter build web --release` → Başarılı (`build/web`)
- **Açık Risk:** Gerçek Supabase/PostgreSQL örneği üzerinde iki bağlantılı yarış testi ve Windows/Android cihaz testleri henüz çalıştırılmadı; yerel ortamda `pub.dev` TLS/proxy nedeniyle `--offline` cache kullanıldı.
- **Sonraki Görev:** T03 (Gerçek PostgreSQL üzerinde eşzamanlılık/yarış ve RPC grant denetimi)
