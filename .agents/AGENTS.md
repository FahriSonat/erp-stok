# Stok Pilot — Codex çalışma talimatları
## Başlangıç
Önce docs/project.md, docs/rules.md, docs/tasks.md, docs/decisions.md ve docs/progress.md oku. UI görevinde docs/design.md zorunlu ve değiştirilemez. Gerçek kodu incele; kaynak belgeler ile çelişkiyi bildir.
## Bağlam haritası
- Mimari ve sync: docs/architecture.md, docs/api.md
- DB: docs/database.md, docs/security.md, docs/testing.md
- Kimlik: docs/auth.md, docs/security.md
- Kurulum/yayın: docs/env.md, docs/deployment.md
- Ticari: docs/payments.md
## Değişmezler
Alış maliyeti, silinemez ledger, negatif stok yasağı, birim koruması, freeze admin dahil, Türkçe UI. UI/Store/RPC yetki kontrolü; _mutate ile yerel iş mutasyonları; managedDialog, runAction, ListenableBuilder ve safeCell kalıpları. Domain saf Dart; Store BuildContext almaz. Eski JSON ve RPC istemcileri korunur. Yeni NestJS/Prisma/Riverpod/Drift mimarisi onaysız dayatılmaz.
## Çalışma döngüsü
Görev ID ve kabul kriterini belirle → kodu incele → küçük plan → kapsam içi değişiklik → migration ve regresyon testleri → diff → progress/ADR güncelle. Terminal komutları Windows PowerShell uyumlu. Üretim, veri silme, ücretli hizmet ve tasarım değişikliği için onay gerekir. Sırları istemciye/loga koyma.
## Son rapor
Değişen dosyalar, gerçek test komutları ve sonuçları, çalıştırılmayan testler, varsayımlar, riskler ve sonraki görev. Kaynak kod görülmeden mevcut uygulama hakkında kesin doğrulama iddia etme.
