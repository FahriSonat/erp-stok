# Stok Pilot (`stok_pilot`)

Küçük ve orta ölçekli işletmeler için geliştirilmiş, çevrimdışı öncelikli (offline-first), rol tabanlı yetkilendirmeye sahip, Türkçe arayüzlü **stok takip, değerleme ve raporlama** uygulaması.

## Özellikler

- **Alış Maliyeti Bazlı Değerleme:** Tüm stok değerleri `₺` alış maliyeti üzerinden hesaplanır.
- **Defter (Ledger) Bütünlüğü:** Ürün ve stok hareketleri silinmez; her değişiklik kalıcı `StockEvent` kaydı üretir.
- **Roller ve Kontroller:** Yönetici (`admin`) ve Çalışan (`staff`) rolleri; ürün bazlı dondurma (`isFrozen`) ve yönetici mesajı (`adminMessage`).
- **Raporlama ve Dışa Aktarma:** Aylık özet, grafikler (`fl_chart`), `.xlsx` ve formül enjeksiyonu korumalı `.csv` dışa aktarma.
- **Çift Çalışma Modu:** Varsayılan yerel mod (`Hive`) ve isteğe bağlı bulut senkronizasyonu (`Supabase`).

## Çalıştırma ve Doğrulama (PowerShell)

```powershell
# Bağımlılıklar
flutter pub get

# Statik analiz
dart analyze

# Flutter birim ve widget testleri
flutter test

# Supabase SQL / RLS / RPC testleri (PGlite)
Push-Location supabase/tests
try { npm ci; npm test } finally { Pop-Location }

# Web release derlemesi
flutter build web --release

# Yerel modda çalıştırma
flutter run -d chrome
# veya masaüstü
flutter run -d windows

# Bulut (Supabase) modunda çalıştırma
Copy-Item config.example.json config.json
flutter run -d chrome --dart-define-from-file=config.json
```
