import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:stok_pilot/domain.dart';
import 'package:stok_pilot/export.dart';
import 'package:stok_pilot/notifications.dart';
import 'package:stok_pilot/store.dart';

class FakeNotifications implements NotificationAdapter {
  final List<({String productId, String productName, String body})> sent =
      <({String productId, String productName, String body})>[];
  bool permissionGranted = true;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> showLowStock({
    required String productId,
    required String productName,
    required String body,
  }) async {
    sent.add((productId: productId, productName: productName, body: body));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box<dynamic> box;
  late FakeNotifications notifications;
  late AppStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('stok_pilot_test_');
    Hive.init(tempDir.path);
    box = await Hive.openBox<dynamic>('test_box');
    notifications = FakeNotifications();
    store = AppStore(box: box, notifications: notifications);
  });

  tearDown(() async {
    store.dispose();
    await box.close();
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('PBKDF2 parola özetleme ve doğrulama çalışır', () async {
    final res = await AppStore.passwordHash('gizliParola123');
    expect(await AppStore.verifyPassword('gizliParola123', res.salt, res.hash), isTrue);
    expect(await AppStore.verifyPassword('yanlis', res.salt, res.hash), isFalse);
  });

  test('İlk kurulum admin oluşturur, maliyet farkı ve birim korumasını uygular', () async {
    expect(store.firstRun, isTrue);
    await store.setupFirstAdmin(
      name: 'Yönetici',
      email: 'admin@test.com',
      password: 'password1',
    );
    expect(store.isAdmin, isTrue);

    final product = Product(
      id: 'p-1',
      name: 'Kahve',
      sku: 'KHV-1',
      category: 'İçecek',
      unit: 'kg',
      cost: 100,
      threshold: 5,
      createdAt: DateTime.utc(2026, 1, 1),
    );
    await store.saveProduct(product);
    await store.move(productId: 'p-1', amount: 10, outgoing: false);
    expect(store.inventory.quantity('p-1'), 10);
    expect(store.inventory.totalValue, 1000);

    // Birim koruması: stok sıfır değilken birim değiştirilemez
    await expectLater(
      store.saveProduct(product.copyWith(unit: 'adet')),
      throwsStateError,
    );

    // Maliyet değişiminde yeniden değerleme: 10 * (150 - 100) = +500
    await store.saveProduct(product.copyWith(cost: 150));
    expect(store.inventory.totalValue, 1500);
    expect(store.events.first.kind, 'edit');
    expect(store.events.first.valueDelta, 500);
  });

  test('Geçersiz hareketler (eksi, NaN, Infinity, yetersiz stok) reddedilir', () async {
    await store.setupFirstAdmin(
      name: 'Admin',
      email: 'a@b.com',
      password: 'password1',
    );
    await store.saveProduct(
      Product(
        id: 'p-1',
        name: 'Un',
        sku: 'UN-1',
        category: 'Gıda',
        unit: 'kg',
        cost: 20,
        threshold: 2,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await store.move(productId: 'p-1', amount: 5, outgoing: false);

    await expectLater(
      store.move(productId: 'p-1', amount: 0, outgoing: false),
      throwsStateError,
    );
    await expectLater(
      store.move(productId: 'p-1', amount: -3, outgoing: true),
      throwsStateError,
    );
    await expectLater(
      store.move(productId: 'p-1', amount: double.nan, outgoing: true),
      throwsStateError,
    );
    await expectLater(
      store.move(productId: 'p-1', amount: double.infinity, outgoing: true),
      throwsStateError,
    );
    await expectLater(
      store.move(productId: 'p-1', amount: 6, outgoing: true),
      throwsStateError,
    );
  });

  test('Çalışan rolü kısıtları ve dondurma (freeze) hem admin hem çalışanı engeller', () async {
    await store.setupFirstAdmin(
      name: 'Admin',
      email: 'admin@x.com',
      password: 'password1',
    );
    await store.createAccount(
      name: 'Çalışan',
      email: 'staff@x.com',
      password: 'password1',
    );
    final p = Product(
      id: 'p-1',
      name: 'Şeker',
      sku: 'SEK-1',
      category: 'Gıda',
      unit: 'kg',
      cost: 30,
      threshold: 2,
      createdAt: DateTime.utc(2026, 1, 1),
    );
    await store.saveProduct(p);
    await store.move(productId: 'p-1', amount: 10, outgoing: false);

    // Çalışan girişi
    await store.logout();
    await store.login(email: 'staff@x.com', password: 'password1');
    expect(store.isAdmin, isFalse);

    await expectLater(
      store.move(productId: 'p-1', amount: 1, outgoing: false),
      throwsStateError,
    );
    await expectLater(store.saveProduct(p), throwsStateError);
    await store.move(productId: 'p-1', amount: 2, outgoing: true);
    expect(store.inventory.quantity('p-1'), 8);

    // Admin ürünü dondurur
    await store.logout();
    await store.login(email: 'admin@x.com', password: 'password1');
    await store.saveProduct(p.copyWith(isFrozen: true, adminMessage: 'Sayım var'));

    await expectLater(
      store.move(productId: 'p-1', amount: 1, outgoing: false),
      throwsStateError,
    );
    await expectLater(
      store.move(productId: 'p-1', amount: 1, outgoing: true),
      throwsStateError,
    );
  });

  test('Eski JSON uyumluluğu ve applyServerControls davranışı', () async {
    final legacy = Product.fromJson(<String, dynamic>{
      'id': 'p-old',
      'name': 'Eski Ürün',
      'sku': 'OLD-1',
      'category': 'Genel',
      'unit': 'adet',
      'cost': 10,
      'threshold': 3,
      'createdAt': '2026-01-01T00:00:00.000Z',
    });
    expect(legacy.adminMessage, '');
    expect(legacy.isFrozen, isFalse);

    await store.setupFirstAdmin(
      name: 'Admin',
      email: 'admin@x.com',
      password: 'password1',
    );
    await store.saveProduct(legacy);
    await store.applyServerControls(<Product>[
      legacy.copyWith(isFrozen: true, adminMessage: 'Sunucu kilidi'),
    ]);
    expect(store.products.first.isFrozen, isTrue);
    expect(store.products.first.adminMessage, 'Sunucu kilidi');
  });

  test('Bildirim eşiği tekrar gönderimi engeller ve stok yükselince sıfırlanır', () async {
    await store.setupFirstAdmin(
      name: 'Admin',
      email: 'admin@x.com',
      password: 'password1',
    );
    await store.setNotificationsEnabled(true);
    await store.saveProduct(
      Product(
        id: 'p-alert',
        name: 'Süt',
        sku: 'SUT-1',
        category: 'İçecek',
        unit: 'lt',
        cost: 40,
        threshold: 5,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );
    // Başlangıçta stok 0 <= 5 -> 1 bildirim
    expect(notifications.sent.length, 1);

    // Tekrar checkAlerts -> ikinci bildirim gitmemeli
    await store.checkAlerts();
    expect(notifications.sent.length, 1);

    // Stok 10'a çıkar -> bayrak sıfırlanır
    await store.move(productId: 'p-alert', amount: 10, outgoing: false);
    // Stok tekrar 4'e düşer -> yeni bildirim gider
    await store.move(productId: 'p-alert', amount: 6, outgoing: true);
    expect(notifications.sent.length, 2);
  });

  test('Ay sınırları, tükenme tahmini, CSV enjeksiyon koruması ve arama geçmişi', () async {
    final now = DateTime.utc(2026, 3, 31);
    final p = Product(
      id: 'p-1',
      name: 'Bardak',
      sku: 'BRD-1',
      category: 'Ambalaj',
      unit: 'adet',
      cost: 2,
      threshold: 10,
      createdAt: DateTime.utc(2026, 3, 1),
    );
    final inv = Inventory(
      products: <Product>[p],
      events: <StockEvent>[
        StockEvent(
          id: 'e-1',
          productId: 'p-1',
          productName: 'Bardak',
          actorId: 'u-1',
          actorName: 'Admin',
          kind: 'in',
          note: 'Giriş',
          delta: 60,
          valueDelta: 120,
          at: DateTime.utc(2026, 3, 1, 10),
        ),
        StockEvent(
          id: 'e-2',
          productId: 'p-1',
          productName: 'Bardak',
          actorId: 'u-1',
          actorName: 'Admin',
          kind: 'out',
          note: 'Çıkış',
          delta: -30,
          valueDelta: -60,
          at: DateTime.utc(2026, 3, 15, 10),
        ),
      ],
    );

    expect(inv.during(DateTime.utc(2026, 3, 1), DateTime.utc(2026, 4, 1)).length, 2);
    expect(inv.depletion(p, now), isNotNull);

    expect(safeCell('=SUM(A1:A2)'), "'=SUM(A1:A2)");
    expect(safeCell('  +1+1'), "'  +1+1");
    expect(safeCell(' @cmd'), "' @cmd");
    expect(safeCell('-10'), "'-10");
    expect(safeCell('Normal'), 'Normal');

    await store.setupFirstAdmin(
      name: 'Admin',
      email: 'admin@x.com',
      password: 'password1',
    );
    for (var i = 1; i <= 10; i++) {
      await store.addSearchTerm('terim-$i');
    }
    expect(store.searchHistory.length, 8);
    expect(store.searchHistory.first, 'terim-10');
  });
}
