import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'notifications.dart';
import 'store.dart';
import 'ui.dart';

const String _cloudUrl = String.fromEnvironment('SUPABASE_URL');
const String _cloudKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initializeDateFormatting('tr_TR');
    await Hive.initFlutter();

    final hasUrl = _cloudUrl.trim().isNotEmpty;
    final hasKey = _cloudKey.trim().isNotEmpty;
    if (hasUrl != hasKey) {
      throw StateError(
        'SUPABASE_URL ve SUPABASE_ANON_KEY birlikte tanımlanmalıdır.',
      );
    }

    SupabaseClient? supabaseClient;
    late String boxName;
    if (hasUrl && hasKey) {
      await Supabase.initialize(
        url: _cloudUrl.trim(),
        anonKey: _cloudKey.trim(), // ignore: deprecated_member_use
      );
      supabaseClient = Supabase.instance.client;
      final host = Uri.parse(_cloudUrl.trim()).host.replaceAll('.', '_');
      boxName = 'stok_cloud_$host';
    } else {
      boxName = 'stok_local';
    }

    final box = await Hive.openBox<dynamic>(boxName);
    final notifications = StockNotifications();
    try {
      await notifications.init();
    } catch (_) {
      // Bildirim başlatma hatası uygulamanın açılışını engellemez.
    }

    final store = AppStore(
      box: box,
      notifications: notifications,
      supabase: supabaseClient,
    );
    runApp(StockApp(store: store));
  } catch (e, st) {
    runApp(_RecoveryApp(error: '$e\n\n$st'));
  }
}

class StockApp extends StatelessWidget {
  const StockApp({super.key, required this.store});

  final AppStore store;

  static ThemeData buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF087F70),
      brightness: brightness,
    );
    final scheme = baseScheme.copyWith(
      primary: isDark ? const Color(0xFF6AD6BD) : const Color(0xFF087F70),
      surface: isDark ? const Color(0xFF182321) : Colors.white,
    );
    final scaffoldBg =
        isDark ? const Color(0xFF101917) : const Color(0xFFF5F7F6);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      fontFamily: 'Segoe UI',
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
          color: scheme.onSurface,
        ),
        headlineSmall: TextStyle(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        titleMedium: TextStyle(
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        bodyMedium: TextStyle(
          color: scheme.onSurface.withValues(alpha: 0.85),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return MaterialApp(
          title: 'Stok Pilot',
          debugShowCheckedModeBanner: false,
          locale: const Locale('tr', 'TR'),
          supportedLocales: const <Locale>[Locale('tr', 'TR')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: store.dark ? ThemeMode.dark : ThemeMode.light,
          home: store.user == null
              ? LoginPage(store: store)
              : StockHome(store: store),
        );
      },
    );
  }
}

class _RecoveryApp extends StatelessWidget {
  const _RecoveryApp({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Başlatma Hatası (Verileriniz silinmedi)',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(error),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
