# Stok Pilot — Geliştirme backlog'u
Tüm aşağıdaki işler planlanmıştır; mevcut özelliklerin yeniden yazılması değil doğrulanması hedeflenir.
| ID | İş | Bağımlılık | Kabul kriteri |
|---|---|---|---|
| T01 | Repo ve sürüm envanteri | — | DDL, lockfile, test ve doküman farkları kaydedildi |
| T02 | Baseline test ve CI | T01 | Flutter/PGlite sonuçları ve platform build kanıtı |
| T03 | DB/RPC güvenlik denetimi | T02 | tenant, grants, replay, gerçek PG yarış testi |
| T04 | Offline cache ve oturum | T03 | hesap izolasyonu, iptal, timeout, pending testleri |
| T05 | Sayısal doğruluk | T03 | ledger mutabakatı, ölçek/yuvarlama ADR |
| T06 | Performans ölçümü | T03 | snapshot, kilit, Hive ölçümleri; sync kararı |
| T07 | Ticari onboarding | T03,T04 | güvenli davet/üyelik ve çalışma alanı açılışı |
| T08 | Abonelik tasarımı | T07 | sağlayıcı ve offline lisans politikası onaylı |
| T09 | Ödeme entegrasyonu | T08 | imzalı webhook, replay, yetki testleri |
| T10 | Dağıtım ve kurtarma | T02,T04 | imzalı paket, staging, restore tatbikatı |
| T11 | Pilot ve KVKK hazırlığı | T05,T06,T07,T09,T10 | kabul testleri, destek ve veri politikası |
Önce T01. Her görev için kapsam, test kanıtı, risk ve progress kaydı gerekir. UI değişiklikleri design.md ile uyumlu olmalı.
