# Stok Pilot — PostgreSQL veri modeli
## Mevcut sözleşme (kaynak mimariye göre)
| Tablo | Sorumluluk / bilinen alanlar |
|---|---|
| workspaces | Çalışma alanı kimliği |
| profiles | id (auth.uid), workspace_id, name, role, active |
| products | workspace kapsamı, doc JSONB, quantity; doc içinde Product alanları ve revision |
| stock_events | workspace_id, id, actor_id ve hareket geçmişi |
Kesin DDL, tipler, FK ve indeksler `supabase/schema.sql` üzerinden doğrulanmalıdır; bu belge yeni şema dayatmaz.
## İşlem bütünlüğü
`apply_operation` tek transaction içinde workspace advisory lock, aktif üyelik, rol, UUID tekrar kontrolü, revision, dondurma, miktar ve birim kontrolü yapar. Miktar ve ledger birlikte değişir. `inventory_snapshot` çalışma alanı verisini döndürür. SKU büyük/küçük harf duyarsız benzersizdir; kapsam ve indeks uygulaması koddan doğrulanır. Ürün ve geçmiş hareket silinmez.
## Değerleme
`in/out`: sunucu maliyeti ile imzalı delta; `edit`: mevcut miktar × maliyet farkı. `create` davranışı mevcut koddan doğrulanır. Yerel quantity = delta toplamı; sunucu quantity ile düzenli mutabakat testi önerilir. Tarih aralıkları [start,end), sunucu kabul zamanı UTC, cihaz zamanı deviceAt.
## Migration ve ticari sertleştirme
SQL migration tek otorite olarak önerilir. `schema.sql` ve tarihli migration birlikte güncellenir; eski alanlar coalesce ile korunur. Mevcut 20260929_product_controls.sql tekrar uygulanabilirlik testini koru. Tenant kapsamlı FK/unique, finite numeric, quantity >= 0, rol ve kind kısıtları mevcut DDL'de denetlenir; eksikler testli migration ile giderilir. UUID aynı fakat payload farklıysa reddetme ve ledger mutabakatı önerilen iyileştirmelerdir. NUMERIC hassasiyeti, ölçek ve yuvarlama ADR ile seçilir. Üretimde destructive DDL yok; staging, backup, restore ve eski istemci testi gerekir.
