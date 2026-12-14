# Stok Pilot — Test stratejisi
## Mevcut test dosyaları
- test/inventory_test.dart: ledger, maliyet farkı, negatif/NaN/Infinity miktar, birim, rol, freeze, eski JSON, PBKDF2, arama geçmişi, eşik, tarih/tahmin, CSV güvenliği.
- test/widget_test.dart: 390x900 ve 1440 genişlik, açık/koyu tema, rol ve canlı dondurma, dialog lifecycle.
- supabase/tests/check.mjs: PGlite, schema ve migration iki kez, RLS, workspace izolasyonu, üyelik iptali, idempotency, aktör/maliyet, revision ve atomik ret.
## PowerShell doğrulama
```powershell
flutter analyze
flutter test
Push-Location supabase/tests
try {
  npm ci
  if ($LASTEXITCODE -ne 0) { throw 'npm ci başarısız' }
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'SQL testleri başarısız' }
} finally { Pop-Location }
flutter build web --release
```
Her komutun çıkış kodunu kontrol et. Kaynak dokümandaki 16 test sayısı güncel doğrulama değildir.
## Ticari yayın kapısı (plan)
Gerçek PostgreSQL üzerinde iki bağlantılı yarış testi: son stok için iki çıkıştan yalnız uygun olan başarılı; farklı workspace erişimi reddedilir; aynı UUID replay tek kayıt; farklı payload replay davranışı tanımlanır. Ağ kesintisi/cevap kaybı, kısmi kuyruk, rol iptali, eski istemci, cache izolasyonu, snapshot mutabakatı, restore ve Windows/Android gerçek cihaz testleri. PGlite tek başına üretim eşzamanlılığı kanıtı değildir. Başarısız veya çalıştırılmamış testler progress içinde belirtilir.
