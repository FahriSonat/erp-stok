# Stok Pilot — Ticari abonelik ve lisans (plan)
Mevcut kaynaklarda ödeme entegrasyonu yoktur. Bu belge stok hareketlerinden ayrı ürün aboneliğini tanımlar; satış fiyatı, KDV veya müşteri cari modülü eklemez.
## Önerilen model
Workspace bazlı abonelik; plan, dönem, durum ve sağlayıcı referansı sunucuda tutulur. Fiyat, sağlayıcı, deneme süresi, kullanıcı limiti, yerel mod lisansı ve offline tolerans kullanıcı onayı bekler. Önerilen durumlar trialing, active, past_due, canceled; kesin geçişler sağlayıcı seçimiyle belirlenir.
## Akış
Güvenilir sunucu checkout başlatır; imzalı webhook doğrulanır; benzersiz event ID ile idempotent kayıt; abonelik ve erişim güncellemesi transaction içinde. İstemci dönüş URL'si ödeme kanıtı değildir. Sıra dışı webhook için sağlayıcı durumuyla mutabakat yapılır. Kart bilgisi saklanmaz.
## Erişim ve offline
Abonelik süresi dolduğunda geçmiş ledger silinmez. Okuma/export, pending gönderimi ve yeni işlem hakları için açık politika belirlenir; mevcut 7 günlük offline auth kuralı lisans süresi değildir. Ödeme sorunu nedeniyle bekleyen işlemler sessizce atılmaz. Ücretli hizmet açmadan önce onay alınır.
## Yayın kriteri
Sandbox ödeme, imza reddi, replay, gecikmiş webhook, iptal, yenileme, tenant izolasyonu, offline ve veri erişimi testleri. Faturalama, tüketici/işletme sözleşmesi, iade ve KVKK yükümlülükleri uzmanla doğrulanır.
