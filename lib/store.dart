import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'domain.dart';
import 'notifications.dart';

class AppStore extends ChangeNotifier with WidgetsBindingObserver {
  AppStore({
    required Box<dynamic> box,
    required NotificationAdapter notifications,
    SupabaseClient? supabase,
    DateTime Function()? clock,
  })  : _box = box,
        _notifications = notifications,
        _supabase = supabase,
        _clock = clock ?? (() => DateTime.now().toUtc()) {
    _dark = _box.get('dark') as bool? ?? false;
    _notificationsEnabled = _box.get('notifications') as bool? ?? false;
    WidgetsBinding.instance.addObserver(this);
  }

  static const _uuid = Uuid();
  static final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 210000,
    bits: 256,
  );

  final Box<dynamic> _box;
  final NotificationAdapter _notifications;
  final SupabaseClient? _supabase;
  final DateTime Function() _clock;

  List<Product> products = <Product>[];
  List<StockEvent> events = <StockEvent>[];
  List<Map<String, dynamic>> pending = <Map<String, dynamic>>[];

  Map<String, dynamic>? user;
  bool busy = false;
  bool _syncing = false;
  bool _dark = false;
  bool _notificationsEnabled = false;
  String syncMessage = 'Yerel mod';
  Timer? _syncTimer;

  bool get cloudEnabled => _supabase != null;
  bool get dark => _dark;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get isAdmin => user?['role'] == 'admin';
  Inventory get inventory => Inventory(products: products, events: events);

  String get _stateKey {
    if (cloudEnabled && user != null) {
      return 'cloud_${user!['workspaceId']}';
    }
    return 'inventory';
  }

  List<Map<String, dynamic>> get accounts {
    final raw = _box.get('accounts');
    if (raw is List) {
      return raw
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }
    return <Map<String, dynamic>>[];
  }

  bool get firstRun => !cloudEnabled && accounts.isEmpty;

  List<String> get searchHistory {
    final uid = user?['id'] as String?;
    if (uid == null) return <String>[];
    final raw = _box.get('search_$uid');
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    return <String>[];
  }

  static Future<({String salt, String hash})> passwordHash(
    String password, {
    List<int>? saltBytes,
  }) async {
    final salt = saltBytes ?? SecretKeyData.random(length: 16).bytes;
    final key = await _pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final hashBytes = await key.extractBytes();
    return (
      salt: base64Encode(salt),
      hash: base64Encode(hashBytes),
    );
  }

  static Future<bool> verifyPassword(
    String password,
    String saltB64,
    String hashB64,
  ) async {
    final salt = base64Decode(saltB64);
    final expected = base64Decode(hashB64);
    final derived = await passwordHash(password, saltBytes: salt);
    final actual = base64Decode(derived.hash);
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  void _read() {
    final raw = _box.get(_stateKey);
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final rawProducts = map['products'] as List? ?? <dynamic>[];
      final rawEvents = map['events'] as List? ?? <dynamic>[];
      final rawPending = map['pending'] as List? ?? <dynamic>[];
      products = rawProducts
          .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      events = rawEvents
          .map((e) => StockEvent.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      pending = rawPending
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } else {
      products = <Product>[];
      events = <StockEvent>[];
      pending = <Map<String, dynamic>>[];
    }
  }

  Future<void> _save() async {
    await _box.put(_stateKey, <String, dynamic>{
      'products': products.map((p) => p.toJson()).toList(),
      'events': events.map((e) => e.toJson()).toList(),
      'pending': pending,
    });
  }

  Future<void> _mutate(Future<void> Function() action) async {
    if (user == null) {
      throw StateError('İşlem yapmak için oturum açmalısınız.');
    }
    if (busy) {
      throw StateError('Başka bir işlem devam ediyor, lütfen bekleyin.');
    }
    busy = true;
    notifyListeners();
    try {
      await action();
      await _save();
    } catch (_) {
      _read();
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
    await checkAlerts();
    if (cloudEnabled) {
      unawaited(sync());
    }
  }

  Future<void> toggleDark(bool value) async {
    _dark = value;
    await _box.put('dark', value);
    notifyListeners();
  }

  Future<void> setNotificationsEnabled(bool value) async {
    if (value) {
      final granted = await _notifications.requestPermission();
      if (!granted) {
        throw StateError('Bildirim izni verilmedi.');
      }
    }
    _notificationsEnabled = value;
    await _box.put('notifications', value);
    notifyListeners();
    if (value) {
      await checkAlerts();
    }
  }

  Future<void> addSearchTerm(String term) async {
    final uid = user?['id'] as String?;
    final cleaned = term.trim();
    if (uid == null || cleaned.isEmpty) return;
    final current = searchHistory
      ..removeWhere((e) => e.toLowerCase() == cleaned.toLowerCase())
      ..insert(0, cleaned);
    if (current.length > 8) {
      current.removeRange(8, current.length);
    }
    await _box.put('search_$uid', current);
    notifyListeners();
  }

  Future<void> clearSearchHistory() async {
    final uid = user?['id'] as String?;
    if (uid == null) return;
    await _box.delete('search_$uid');
    notifyListeners();
  }

  Future<void> setupFirstAdmin({
    required String name,
    required String email,
    required String password,
  }) async {
    if (cloudEnabled || !firstRun) {
      throw StateError('İlk kurulum yalnızca boş yerel modda yapılabilir.');
    }
    await _createLocalAccount(
      name: name,
      email: email,
      password: password,
      role: 'admin',
      requireAdmin: false,
    );
    await login(email: email, password: password);
  }

  Future<void> createAccount({
    required String name,
    required String email,
    required String password,
    String role = 'staff',
  }) async {
    if (cloudEnabled) {
      throw StateError('Bulut modunda hesaplar Supabase üzerinden yönetilir.');
    }
    await _createLocalAccount(
      name: name,
      email: email,
      password: password,
      role: role,
      requireAdmin: true,
    );
    notifyListeners();
  }

  Future<void> _createLocalAccount({
    required String name,
    required String email,
    required String password,
    required String role,
    required bool requireAdmin,
  }) async {
    if (requireAdmin && !isAdmin) {
      throw StateError('Yeni hesap oluşturma yetkisi yalnızca yöneticidedir.');
    }
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty) {
      throw StateError('Ad soyad boş olamaz.');
    }
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw StateError('Geçerli bir e-posta adresi girin.');
    }
    if (password.length < 6) {
      throw StateError('Parola en az 6 karakter olmalıdır.');
    }
    final list = accounts;
    if (list.any((a) => (a['email'] as String).toLowerCase() == cleanEmail)) {
      throw StateError('Bu e-posta adresi ile kayıtlı bir hesap zaten var.');
    }
    final derived = await passwordHash(password);
    list.add(<String, dynamic>{
      'id': _uuid.v4(),
      'name': cleanName,
      'email': cleanEmail,
      'role': role == 'admin' ? 'admin' : 'staff',
      'salt': derived.salt,
      'hash': derived.hash,
    });
    await _box.put('accounts', list);
  }

  Future<void> login({
    required String email,
    required String password,
    bool offline = false,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || password.isEmpty) {
      throw StateError('E-posta ve parola zorunludur.');
    }

    if (!cloudEnabled) {
      final list = accounts;
      final match = list.cast<Map<String, dynamic>?>().firstWhere(
            (a) => (a?['email'] as String?)?.toLowerCase() == cleanEmail,
            orElse: () => null,
          );
      if (match == null) {
        throw StateError('E-posta veya parola hatalı.');
      }
      final ok = await verifyPassword(
        password,
        match['salt'] as String,
        match['hash'] as String,
      );
      if (!ok) {
        throw StateError('E-posta veya parola hatalı.');
      }
      user = Map<String, dynamic>.from(match);
      syncMessage = 'Yerel mod';
      _read();
      notifyListeners();
      await checkAlerts();
      return;
    }

    if (offline) {
      final rawCached = _box.get('cached_$cleanEmail');
      if (rawCached is! Map) {
        throw StateError(
          'Bu cihazda çevrimdışı giriş için önbellek bulunamadı. İlk giriş çevrimiçi olmalıdır.',
        );
      }
      final cached = Map<String, dynamic>.from(rawCached);
      final ok = await verifyPassword(
        password,
        cached['salt'] as String,
        cached['hash'] as String,
      );
      if (!ok) {
        throw StateError('E-posta veya parola hatalı.');
      }
      final verifiedAt = DateTime.parse(cached['verifiedAt'] as String).toUtc();
      if (_clock().difference(verifiedAt).inDays >= 7) {
        throw StateError(
          'Çevrimdışı giriş süresi (7 gün) dolmuştur. Lütfen çevrimiçi giriş yapın.',
        );
      }
      user = <String, dynamic>{
        'id': cached['id'],
        'name': cached['name'],
        'email': cached['email'],
        'role': cached['role'],
        'workspaceId': cached['workspaceId'],
      };
      syncMessage = 'Çevrimdışı önbellek';
      _read();
      notifyListeners();
      await checkAlerts();
      return;
    }

    final client = _supabase!;
    final res = await client.auth.signInWithPassword(
      email: cleanEmail,
      password: password,
    );
    final authUser = res.user;
    if (authUser == null) {
      throw StateError('Bulut oturumu başlatılamadı.');
    }

    final profile = await client
        .from('profiles')
        .select('id, workspace_id, name, role, active')
        .eq('id', authUser.id)
        .maybeSingle();

    if (profile == null || profile['active'] != true) {
      await client.auth.signOut();
      throw StateError('Aktif çalışma alanı üyeliğiniz bulunamadı.');
    }

    final derived = await passwordHash(password);
    final userMap = <String, dynamic>{
      'id': profile['id'],
      'name': profile['name'],
      'email': cleanEmail,
      'role': profile['role'],
      'workspaceId': profile['workspace_id'],
    };

    await _box.put('cached_$cleanEmail', <String, dynamic>{
      ...userMap,
      'salt': derived.salt,
      'hash': derived.hash,
      'verifiedAt': _clock().toIso8601String(),
    });

    user = userMap;
    _read();
    _startSyncTimer();
    notifyListeners();
    await sync();
  }

  void _startSyncTimer() {
    _syncTimer?.cancel();
    if (!cloudEnabled) return;
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(sync());
    });
  }

  Future<void> logout() async {
    _syncTimer?.cancel();
    _syncTimer = null;
    if (cloudEnabled) {
      try {
        await _supabase!.auth.signOut();
      } catch (_) {}
    }
    user = null;
    products = <Product>[];
    events = <StockEvent>[];
    pending = <Map<String, dynamic>>[];
    syncMessage = cloudEnabled ? 'Bağlantı bekleniyor' : 'Yerel mod';
    notifyListeners();
  }

  Future<void> saveProduct(Product draft) async {
    await _mutate(() async {
      if (!isAdmin) {
        throw StateError('Ürün ekleme veya düzenleme yetkiniz yok.');
      }
      validateProduct(draft);
      final cleanSku = draft.sku.trim();
      final skuLower = cleanSku.toLowerCase();
      final existingIdx = products.indexWhere((p) => p.id == draft.id);

      final duplicateSku = products.any(
        (p) => p.id != draft.id && p.sku.trim().toLowerCase() == skuLower,
      );
      if (duplicateSku) {
        throw StateError('Bu stok kodu ($cleanSku) başka bir üründe kullanılıyor.');
      }

      final now = _clock();
      final eid = _uuid.v4();

      if (existingIdx < 0) {
        final created = draft.copyWith(
          name: draft.name.trim(),
          sku: cleanSku,
          category: draft.category.trim(),
          unit: draft.unit.trim(),
          createdAt: now,
        );
        final event = StockEvent(
          id: eid,
          productId: created.id,
          productName: created.name,
          actorId: user!['id'] as String,
          actorName: user!['name'] as String,
          kind: 'create',
          note: 'Ürün oluşturuldu',
          delta: 0,
          valueDelta: 0,
          at: now,
          deviceAt: now,
        );
        products = <Product>[created, ...products];
        events = <StockEvent>[event, ...events];
        if (cloudEnabled) {
          pending = <Map<String, dynamic>>[
            ...pending,
            <String, dynamic>{
              'eid': eid,
              'type': 'saveProduct',
              'actorId': user!['id'],
              'product': created.toJson(),
              'note': event.note,
              'deviceAt': now.toIso8601String(),
            },
          ];
        }
      } else {
        final existing = products[existingIdx];
        final currentQty = inventory.quantity(existing.id);
        if (currentQty != 0 && draft.unit.trim() != existing.unit) {
          throw StateError('Stok sıfır değilken birim değiştirilemez.');
        }
        final updated = draft.copyWith(
          name: draft.name.trim(),
          sku: cleanSku,
          category: draft.category.trim(),
          unit: draft.unit.trim(),
          createdAt: existing.createdAt,
          revision: existing.revision,
        );
        final valueDelta = currentQty * (updated.cost - existing.cost);
        final notes = <String>[];
        if (updated.cost != existing.cost) {
          notes.add('Maliyet güncellendi');
        }
        if (updated.isFrozen != existing.isFrozen) {
          notes.add(
            updated.isFrozen
                ? 'Stok işlemleri donduruldu'
                : 'Stok dondurma kaldırıldı',
          );
        }
        if (updated.adminMessage != existing.adminMessage) {
          notes.add('Yönetici mesajı güncellendi');
        }
        final noteText =
            notes.isEmpty ? 'Ürün bilgileri güncellendi' : notes.join(', ');

        final event = StockEvent(
          id: eid,
          productId: updated.id,
          productName: updated.name,
          actorId: user!['id'] as String,
          actorName: user!['name'] as String,
          kind: 'edit',
          note: noteText,
          delta: 0,
          valueDelta: valueDelta,
          at: now,
          deviceAt: now,
        );
        final nextProducts = List<Product>.from(products);
        nextProducts[existingIdx] = updated;
        products = nextProducts;
        events = <StockEvent>[event, ...events];
        if (cloudEnabled) {
          pending = <Map<String, dynamic>>[
            ...pending,
            <String, dynamic>{
              'eid': eid,
              'type': 'saveProduct',
              'actorId': user!['id'],
              if (existing.revision != null)
                'expectedRevision': existing.revision,
              'product': updated.toJson(),
              'note': noteText,
              'deviceAt': now.toIso8601String(),
            },
          ];
        }
      }
    });
  }

  Future<void> move({
    required String productId,
    required double amount,
    required bool outgoing,
    String note = '',
  }) async {
    await _mutate(() async {
      if (!outgoing && !isAdmin) {
        throw StateError('Stok girişi yetkisi yalnızca yöneticidedir.');
      }
      final idx = products.indexWhere((p) => p.id == productId);
      if (idx < 0) {
        throw StateError('Ürün bulunamadı.');
      }
      final product = products[idx];
      if (product.isFrozen) {
        throw StateError(
          'Bu ürünün stok işlemleri yönetici tarafından dondurulmuştur.',
        );
      }
      final available = inventory.quantity(productId);
      validateMovement(amount, available, outgoing);

      final now = _clock();
      final eid = _uuid.v4();
      final delta = outgoing ? -amount : amount;
      final valueDelta = delta * product.cost;
      final cleanNote = note.trim().isEmpty
          ? (outgoing ? 'Stok çıkışı' : 'Stok girişi')
          : note.trim();

      final event = StockEvent(
        id: eid,
        productId: product.id,
        productName: product.name,
        actorId: user!['id'] as String,
        actorName: user!['name'] as String,
        kind: outgoing ? 'out' : 'in',
        note: cleanNote,
        delta: delta,
        valueDelta: valueDelta,
        at: now,
        deviceAt: now,
      );
      events = <StockEvent>[event, ...events];
      if (cloudEnabled) {
        pending = <Map<String, dynamic>>[
          ...pending,
          <String, dynamic>{
            'eid': eid,
            'type': 'move',
            'actorId': user!['id'],
            'productId': product.id,
            'amount': amount,
            'outgoing': outgoing,
            'note': cleanNote,
            'deviceAt': now.toIso8601String(),
          },
        ];
      }
    });
  }

  Future<void> seedExample() async {
    await _mutate(() async {
      if (!isAdmin) {
        throw StateError('Örnek veri yükleme yetkisi yalnızca yöneticidedir.');
      }
      if (cloudEnabled || products.isNotEmpty) {
        throw StateError('Örnek veri yalnızca boş yerel çalışma alanında yüklenebilir.');
      }
      final now = _clock();
      final samples = <({Product p, double initialQty})>[
        (
          p: Product(
            id: _uuid.v4(),
            name: 'Arabica Çekirdek Kahve',
            sku: 'KHV-001',
            category: 'İçecek',
            unit: 'kg',
            cost: 420,
            threshold: 10,
            createdAt: now.subtract(const Duration(days: 20)),
          ),
          initialQty: 24,
        ),
        (
          p: Product(
            id: _uuid.v4(),
            name: 'Karton Bardak 8 oz',
            sku: 'AMB-014',
            category: 'Ambalaj',
            unit: 'adet',
            cost: 1.85,
            threshold: 500,
            createdAt: now.subtract(const Duration(days: 15)),
          ),
          initialQty: 320,
        ),
        (
          p: Product(
            id: _uuid.v4(),
            name: 'Yulaf Sütü Barista',
            sku: 'SUT-003',
            category: 'İçecek',
            unit: 'lt',
            cost: 88,
            threshold: 12,
            createdAt: now.subtract(const Duration(days: 10)),
            adminMessage: 'Sayım öncesi kontrol edilecek.',
          ),
          initialQty: 18,
        ),
      ];

      final newProducts = <Product>[];
      final newEvents = <StockEvent>[];
      for (final item in samples) {
        newProducts.add(item.p);
        newEvents.add(
          StockEvent(
            id: _uuid.v4(),
            productId: item.p.id,
            productName: item.p.name,
            actorId: user!['id'] as String,
            actorName: user!['name'] as String,
            kind: 'create',
            note: 'Örnek ürün oluşturuldu',
            delta: 0,
            valueDelta: 0,
            at: item.p.createdAt,
          ),
        );
        newEvents.add(
          StockEvent(
            id: _uuid.v4(),
            productId: item.p.id,
            productName: item.p.name,
            actorId: user!['id'] as String,
            actorName: user!['name'] as String,
            kind: 'in',
            note: 'Başlangıç stoğu',
            delta: item.initialQty,
            valueDelta: item.initialQty * item.p.cost,
            at: item.p.createdAt.add(const Duration(minutes: 5)),
          ),
        );
      }
      products = newProducts;
      events = newEvents..sort((a, b) => b.at.compareTo(a.at));
    });
  }

  /// Sunucu anlık görüntüsündeki dondurma ve yönetici mesajlarını yerel ürünlere uygular.
  /// Aktif yöneticinin kuyruktaki kendi ürün düzenlemesi hariç tutulur.
  Future<void> applyServerControls(List<Product> serverProducts) async {
    final byId = <String, Product>{for (final p in serverProducts) p.id: p};
    final unsentAdminEdits = <String>{
      for (final op in pending)
        if (op['type'] == 'saveProduct' && op['actorId'] == user?['id'])
          (op['product'] as Map?)?['id']?.toString() ?? '',
    };

    var changed = false;
    final updated = <Product>[];
    for (final local in products) {
      final remote = byId[local.id];
      if (remote == null || unsentAdminEdits.contains(local.id)) {
        updated.add(local);
        continue;
      }
      if (local.isFrozen != remote.isFrozen ||
          local.adminMessage != remote.adminMessage) {
        updated.add(
          local.copyWith(
            isFrozen: remote.isFrozen,
            adminMessage: remote.adminMessage,
          ),
        );
        changed = true;
      } else {
        updated.add(local);
      }
    }

    if (changed) {
      products = updated;
      await _save();
      notifyListeners();
    }
  }

  Future<void> sync() async {
    if (!cloudEnabled || user == null || _syncing) return;
    _syncing = true;
    try {
      final client = _supabase!;
      if (client.auth.currentUser?.id != user!['id']) {
        syncMessage = 'Oturum eşleşmiyor';
        notifyListeners();
        return;
      }

      final profile = await client
          .from('profiles')
          .select('id, workspace_id, name, role, active')
          .eq('id', user!['id'])
          .maybeSingle();

      if (profile == null ||
          profile['active'] != true ||
          profile['workspace_id'] != user!['workspaceId']) {
        syncMessage = 'Üyelik doğrulanamadı';
        notifyListeners();
        return;
      }

      user = <String, dynamic>{
        ...user!,
        'role': profile['role'],
        'name': profile['name'],
      };

      final preSnap = await client
          .rpc('inventory_snapshot')
          .timeout(const Duration(seconds: 20));
      if (preSnap is Map) {
        final remoteProducts = (preSnap['products'] as List? ?? <dynamic>[])
            .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        await applyServerControls(remoteProducts);
      }

      final uid = user!['id'];
      if (pending.any((op) => op['actorId'] != uid)) {
        syncMessage = 'Başka kullanıcıya ait bekleyen işlem var';
        notifyListeners();
        return;
      }

      while (pending.isNotEmpty) {
        final op = pending.first;
        await client
            .rpc('apply_operation', params: <String, dynamic>{'operation': op})
            .timeout(const Duration(seconds: 20));
        pending = pending.sublist(1);
        await _save();
      }

      final snap = await client
          .rpc('inventory_snapshot')
          .timeout(const Duration(seconds: 20));
      if (snap is Map) {
        products = (snap['products'] as List? ?? <dynamic>[])
            .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        events = (snap['events'] as List? ?? <dynamic>[])
            .map((e) => StockEvent.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        await _save();
      }
      syncMessage = 'Senkronize edildi';
      await checkAlerts();
    } catch (e) {
      syncMessage = 'Senkronizasyon hatası: ${e.toString().replaceFirst('Bad state: ', '')}';
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> useServerSnapshot() async {
    if (!cloudEnabled || user == null) return;
    final backupKey =
        'rejected_${_stateKey}_${_clock().microsecondsSinceEpoch}';
    await _box.put(backupKey, List<Map<String, dynamic>>.from(pending));
    pending = <Map<String, dynamic>>[];
    await _save();
    await sync();
  }

  Future<void> checkAlerts() async {
    if (user == null) return;
    final inv = inventory;
    for (final p in products) {
      final qty = inv.quantity(p.id);
      final alertKey = 'alert_${_stateKey}_${p.id}';
      final alreadySent = _box.get(alertKey) as bool? ?? false;
      if (qty <= p.threshold) {
        if (!alreadySent) {
          await _box.put(alertKey, true);
          if (_notificationsEnabled) {
            await _notifications.showLowStock(
              productId: p.id,
              productName: p.name,
              body: 'Mevcut stok: $qty ${p.unit} (Sınır: ${p.threshold} ${p.unit})',
            );
          }
        }
      } else if (alreadySent) {
        await _box.put(alertKey, false);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && cloudEnabled && user != null) {
      unawaited(sync());
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
