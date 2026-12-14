import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

abstract class NotificationAdapter {
  Future<void> init();
  Future<bool> requestPermission();
  Future<void> showLowStock({
    required String productId,
    required String productName,
    required String body,
  });
}

class StockNotifications implements NotificationAdapter {
  StockNotifications([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static int notificationIdFor(String productId) {
    var h = 0;
    for (final c in productId.codeUnits) {
      h = ((h * 31) + c) & 0x7fffffff;
    }
    return h;
  }

  @override
  Future<void> init() async {
    if (kIsWeb || _initialized) return;
    const android = AndroidInitializationSettings('ic_stat_stock');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const windows = WindowsInitializationSettings(
      appName: 'Stok Pilot',
      appUserModelId: 'com.stokpilot.app',
      guid: '8f3b2c4e-9b14-4d9d-9a43-5c81f6e2d001',
    );
    const settings = InitializationSettings(
      android: android,
      iOS: darwin,
      macOS: darwin,
      windows: windows,
    );
    await _plugin.initialize(settings);
    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    if (!_initialized) {
      await init();
    }
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      final granted = await androidImpl.requestNotificationsPermission();
      return granted ?? true;
    }
    final iosImpl = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (iosImpl != null) {
      final granted = await iosImpl.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    return true;
  }

  @override
  Future<void> showLowStock({
    required String productId,
    required String productName,
    required String body,
  }) async {
    if (kIsWeb) return;
    if (!_initialized) {
      await init();
    }
    const androidDetails = AndroidNotificationDetails(
      'low_stock',
      'Düşük Stok Uyarıları',
      channelDescription: 'Kritik sınırın altına düşen ürünler için uyarılar',
      importance: Importance.high,
      priority: Priority.high,
    );
    const darwinDetails = DarwinNotificationDetails();
    const windowsDetails = WindowsNotificationDetails();
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      windows: windowsDetails,
    );
    await _plugin.show(
      notificationIdFor(productId),
      'Düşük stok: $productName',
      body,
      details,
    );
  }
}
