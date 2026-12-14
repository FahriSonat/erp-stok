# Stok Pilot — Dağıtım ve operasyon
## PowerShell derleme
```powershell
flutter pub get
flutter build windows --release --dart-define-from-file=config.json
flutter build appbundle --release --dart-define-from-file=config.json
flutter build web --release --dart-define-from-file=config.json
```
Windows release dizininin tamamı paketlenir; installer, imza ve güvenli güncelleme planlanır. Android kaynak dokümanda debug imzalıdır; mağaza öncesi release keystore gerekir. iOS için macOS ve Apple imzası gerekir. Web statik hosting ve cache sürümleme; offline ilk açılış mevcut kapsamda desteklenmez.
## Yayın akışı (öneri)
PR → analiz/test → staging DB migration → smoke ve eski istemci testi → onay → üretim migration → istemci rollout. Migration yöntemi repo incelenince kesinleşir. Tek migration çalıştırıcısı, backup ve geri dönüş planı zorunlu. Eski istemciler kullanımdayken uyumsuz kolon/RPC kaldırma yok.
## Operasyon
Hata oranı, RPC gecikmesi, lock wait, snapshot boyutu, pending yaşı, DB disk ve backup izlenir; kişisel veri/sır loglanmaz. RPO/RTO, saklama süresi, hosting ve destek politikası pilot öncesi kararlaştırılır. Restore tatbikatı ve olay müdahale prosedürü gerekir. Üretim işlemleri açık onayla yapılır.
