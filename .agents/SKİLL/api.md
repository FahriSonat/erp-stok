# Stok Pilot — RPC ve istemci sözleşmesi
## Mevcut yüzey
| İşlem | Kanal | Yetki |
|---|---|---|
| Giriş | Supabase Auth | geçerli hesap |
| Profil okuma | profiles SELECT | yalnız kendi profil kaydı |
| inventory_snapshot() | RPC | aktif çalışma alanı üyesi |
| apply_operation(jsonb) | RPC | işlem türüne göre admin/staff |
`apply_operation` için kesin JSON zarfı kaynak koddan doğrulanır. Bilinen alanlar: eid (işlem UUID), actorId, expectedRevision, product, hareket türü ve miktar bilgisi. İstemci aktör, maliyet, workspace veya kabul zamanı konusunda otorite değildir.
## Akış
Önce profil ve snapshot kontrolleri; ardından aynı kullanıcıya ait pending kayıtlarını sırayla gönder; her çağrı 20 saniye timeout; başarıyı Hive'a kaydet; sonunda snapshot al. Timeout sonucu belirsizdir: aynı UUID ile tekrar dene, yeni UUID üretme. Revision çakışması veya yetki reddinde otomatik üzerine yazma yok; kullanıcıya Türkçe hata göster.
## Geliştirme
Doğrudan ürün/hareket PostgREST sorgusu ekleme. RPC sözleşmesi değişirse eski istemci testi ve migration zorunlu. Öneri: makinece okunabilir hata kodları (yetki, dondurma, stok, revision, ağ) ve sözleşme sürümü; kesin kodlar henüz seçilmedi. Ticari üyelik/ödeme endpointleri ayrı güvenilir sunucu yüzeyi olarak tasarlanacak.
