import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:stok_pilot/domain.dart';
import 'package:stok_pilot/main.dart';
import 'package:stok_pilot/notifications.dart';
import 'package:stok_pilot/store.dart';

class _FakeNotifications implements NotificationAdapter {
  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> showLowStock({
    required String productId,
    required String productName,
    required String body,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box<dynamic> box;
  late AppStore store;

  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('stok_widget_test_');
    Hive.init(tempDir.path);
    box = await Hive.openBox<dynamic>('widget_test_box');
    store = AppStore(box: box, notifications: _FakeNotifications());
  });

  tearDown(() async {
    store.dispose();
    await box.close();
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('390px mobil ekranda ilk kurulum ve koyu tema sorunsuz çalışır', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(StockApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Her şey kontrolünüzde.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Test Admin');
    await tester.enterText(find.byType(TextField).at(1), 'admin@test.com');
    await tester.enterText(find.byType(TextField).at(2), 'secret123');
    await tester.tap(find.text('Yönetici hesabı oluştur'));
    for (var i = 0; i < 60 && store.user == null; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
    await tester.pumpAndSettle();

    expect(find.text('Genel bakış'), findsWidgets);

    // Koyu tema geçişi
    await tester.runAsync(() => store.toggleDark(true));
    await tester.pumpAndSettle();
    expect(store.dark, isTrue);
  });

  testWidgets('1440px masaüstü ekranda çalışan rolü ve canlı dondurma tepkisi', (tester) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final p = Product(
      id: 'p-1',
      name: 'Espresso Çekirdek',
      sku: 'ESP-1',
      category: 'İçecek',
      unit: 'kg',
      cost: 300,
      threshold: 5,
      createdAt: DateTime.utc(2026, 1, 1),
    );

    await tester.runAsync(() async {
      await store.setupFirstAdmin(
        name: 'Admin',
        email: 'admin@test.com',
        password: 'secret123',
      );
      await store.createAccount(
        name: 'Çalışan',
        email: 'staff@test.com',
        password: 'secret123',
      );
      await store.saveProduct(p);
      await store.move(productId: 'p-1', amount: 12, outgoing: false);
      await store.logout();
      await store.login(email: 'staff@test.com', password: 'secret123');
    });

    await tester.pumpWidget(StockApp(store: store));
    await tester.pumpAndSettle();

    // Çalışan rolünde "Ürün ekle" butonu görünmez
    expect(find.text('Ürün ekle'), findsNothing);

    // Ürünler sekmesine geç ve detay diyalogunu aç
    await tester.tap(find.text('Ürünler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Espresso Çekirdek'));
    await tester.pumpAndSettle();

    expect(find.text('Stok hareketi'), findsOneWidget);

    // Diyalog açıkken sunucu kontrolü ürünü dondurur
    await tester.runAsync(
      () => store.applyServerControls(<Product>[
        p.copyWith(isFrozen: true, adminMessage: 'Acil sayım'),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('⛔ STOK İŞLEMLERİ DONDURULDU'), findsOneWidget);
    expect(find.text('İşlemler donduruldu'), findsOneWidget);

    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
  });
}
