# Stok Pilot — Ortam ve kurulum
## Gereksinimler
Windows PowerShell, Flutter/Dart SDK, Git, Node.js/npm; Windows derlemesi için Visual Studio Desktop development with C++. Kaynak doküman Dart >=3.8.0 <4.0.0 bildiriyor; gerçek SDK ve lockfile doğrulanmalı.
```powershell
flutter doctor -v
flutter --version
flutter pub get
flutter devices
Copy-Item config.example.json config.json
```
## Bulut yapılandırması
```json
{"SUPABASE_URL":"https://PROJECT.supabase.co","SUPABASE_ANON_KEY":"PUBLIC_ANON_KEY"}
```
Her iki alan birlikte verilirse bulut modu, ikisi de yoksa yerel mod; tek alan hata. Anon anahtar public istemci anahtarıdır; service_role, DB parolası ve ödeme sırları asla istemciye konmaz. config.json ve ortam dosyalarını Git dışında tut; örnek dosyada gerçek sır bulunmasın.
```powershell
flutter run -d windows
flutter run -d chrome --dart-define-from-file=config.json
```
Dev/staging/prod ayrı Supabase projeleri ve yapılandırmalar kullanmalı (öneri). Üretim config ile geliştirme testi yapma. iOS derleme Windows üzerinde yerel olarak yapılamaz; macOS build ortamı gerekir.
