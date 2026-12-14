# Stok Pilot — Kimlik doğrulama ve yetkilendirme
## Mevcut
Yerel ilk hesap admin; sonraki hesapları admin oluşturur, varsayılan staff. PBKDF2-HMAC-SHA256, 210000 iterasyon, 16 byte salt, 256 bit çıktı. Bulutta Supabase Auth ve aktif profiles kaydı kullanılır. İlk giriş online; aynı cihazda son doğrulamadan itibaren 7 günden kısa sürede cached_<email> ile offline giriş mümkündür. Offline giriş sunucu yetkisi vermez; sync güncel profil/rol/workspace doğrular.
| Yetki | admin | staff |
|---|---|---|
| Görüntüleme, rapor, export | Evet | Evet |
| Stok çıkışı | Evet | Evet |
| Stok girişi, ürün düzenleme, freeze | Evet | Hayır |
| Yerel çalışan oluşturma | Evet | Hayır |
Dondurulan üründe her iki rolün giriş/çıkışı yasaktır. UI + AppStore + RPC kontrolü zorunlu. Bulut rol yönetimi mevcut uygulama dışında yapılır.
## Ticari hedef
Davet, üyelik iptali, parola sıfırlama ve güvenli cihaz kayıt politikası tasarlanacak. Offline 7 gün kuralı iptalin anında uygulanmasını garanti etmez; risk kabulü ve hassas veri politikası gereklidir. Logout/hesap değişiminde cache ve pending başka kullanıcıya sızmamalı; kayıp işlemler açık onay olmadan silinmemeli. Çoklu workspace üyeliği mevcut şemada doğrulanmadan varsayılmaz.
