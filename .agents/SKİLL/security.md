# Stok Pilot — Güvenlik modeli
## Mevcut sınırlar
RLS workspaces/profiles/products/stock_events üzerinde etkin olarak belgelenmiş. anon/authenticated doğrudan tablo erişimi kısıtlı; own_profile SELECT istisnası. RPC SECURITY DEFINER, boş search_path, şema nitelikli adlar, auth.uid ve active profile kontrolü. İstemci actorId/actorName/valueDelta/at güvenilir değildir. Workspace izolasyonu ve rol her çağrıda kontrol edilir. Freeze admin dahil herkese uygulanır.
## İstemci
Yerel Hive şifresiz; cihaz erişimine karşı rol sistemi güvenlik sınırı değildir. PBKDF2 mevcut parametrelerini koru, parola/salt/hash/token loglama. service_role ve DB sırları istemciye konmaz. Offline cache ve cihaz saati manipülasyonu tehdit modeline alınır. Güvenli depolama/şifreleme geçişi veri kaybı olmadan tasarlanır.
## Sunucu sertleştirme (plan)
RPC EXECUTE grants ve owner yetkilerini denetle; PUBLIC/anon erişimini kaldır, minimum yetki. SECURITY DEFINER yalnız gerekliyse. Tenant kapsamlı sorgu, UUID replay/payload kontrolü, rate limit, giriş doğrulama ve kaynak tüketimi sınırları. Gerçek PostgreSQL yarış ve yetki testleri zorunlu. Ödeme sırları sunucu tarafında, webhook imza doğrulaması.
## Dışa aktarma ve gizlilik
safeCell ile başında boşluk olsa da =,+,@,- metinlerini kaçır; Excel metin hücreleri de formül olarak yorumlanmamalı. KVKK kapsamında veri envanteri, aydınlatma, saklama, erişim ve silme talepleri için hukuki değerlendirme gerekir. Ledger silmeme kuralı kişisel veri yükümlülüklerini otomatik ortadan kaldırmaz. Üretim yedekleri, erişim kayıtları ve olay müdahalesi pilot öncesi planlanır.
