import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import 'domain.dart';
import 'export.dart';
import 'store.dart';

const _uuid = Uuid();

final _currencyFmt = NumberFormat.currency(
  locale: 'tr_TR',
  symbol: '₺',
  decimalDigits: 2,
);
final _numFmt = NumberFormat.decimalPattern('tr_TR');
final _dateFmt = DateFormat('dd MMM yyyy', 'tr_TR');
final _dateTimeFmt = DateFormat('dd MMM HH:mm', 'tr_TR');
final _monthFmt = DateFormat('MMMM yyyy', 'tr_TR');

Future<T?> managedDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) async {
  final navigator = Navigator.of(context);
  final route = DialogRoute<T>(
    context: context,
    builder: builder,
  );
  final future = navigator.push<T>(route);
  final result = await future;
  await route.completed;
  return result;
}

Future<void> runAction(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (!context.mounted) return;
    if (success != null && success.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success)),
      );
    }
  } catch (e) {
    if (!context.mounted) return;
    final msg = e.toString().replaceFirst('Bad state: ', '');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

class Brand extends StatelessWidget {
  const Brand({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 180,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                Icons.layers_rounded,
                color: scheme.onPrimary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'stok',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
                letterSpacing: -0.6,
              ),
            ),
            Text(
              'pilot',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
                letterSpacing: -0.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.store});

  final AppStore store;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _offline = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.store.firstRun) {
        await widget.store.setupFirstAdmin(
          name: _nameCtrl.text,
          email: _emailCtrl.text,
          password: _passCtrl.text,
        );
      } else {
        await widget.store.login(
          email: _emailCtrl.text,
          password: _passCtrl.text,
          offline: _offline,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFirst = widget.store.firstRun;
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Brand(),
                    const SizedBox(height: 24),
                    Text(
                      isFirst ? 'Her şey kontrolünüzde.' : 'Tekrar hoş geldiniz.',
                      style: theme.textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isFirst
                          ? 'İlk yönetici hesabını oluşturarak yerel çalışma alanınızı başlatın.'
                          : 'Devam etmek için çalışma alanı hesabınızla giriş yapın.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    if (isFirst) ...<Widget>[
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Ad soyad',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'E-posta',
                        prefixIcon: Icon(Icons.mail_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passCtrl,
                      obscureText: true,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Parola',
                        prefixIcon: Icon(Icons.lock_outline_rounded),
                      ),
                    ),
                    if (widget.store.cloudEnabled && !isFirst) ...<Widget>[
                      const SizedBox(height: 12),
                      CheckboxListTile(
                        value: _offline,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (v) => setState(() => _offline = v ?? false),
                        title: const Text('Çevrimdışı giriş'),
                        subtitle: const Text(
                          'Son başarılı çevrimiçi girişten itibaren 7 gün geçerlidir.',
                        ),
                      ),
                    ],
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(isFirst ? 'Yönetici hesabı oluştur' : 'Giriş yap'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum ProductFilter { all, low, frozen }

class StockHome extends StatefulWidget {
  const StockHome({super.key, required this.store});

  final AppStore store;

  @override
  State<StockHome> createState() => _StockHomeState();
}

class _StockHomeState extends State<StockHome> {
  int _tab = 0;
  ProductFilter _filter = ProductFilter.all;
  String _query = '';
  final _searchCtrl = TextEditingController();
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _goLowStock() {
    setState(() {
      _tab = 1;
      _filter = ProductFilter.low;
    });
  }

  void _changeMonth(int delta) {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final candidate = DateTime(_month.year, _month.month + delta);
    if (candidate.isAfter(currentMonth)) return;
    setState(() => _month = candidate);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pad = wide ? 36.0 : 20.0;

    final destinations = const <({IconData icon, String label})>[
      (icon: Icons.grid_view_rounded, label: 'Genel bakış'),
      (icon: Icons.inventory_2_outlined, label: 'Ürünler'),
      (icon: Icons.swap_horiz_rounded, label: 'Hareketler'),
      (icon: Icons.bar_chart_rounded, label: 'Raporlar'),
      (icon: Icons.settings_outlined, label: 'Ayarlar'),
    ];

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1450),
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  child: switch (_tab) {
                    0 => _overviewPage(context),
                    1 => _productsPage(context),
                    2 => _eventsPage(context),
                    3 => _reportsPage(context),
                    _ => _settingsPage(context),
                  },
                ),
              ),
              const SizedBox(height: 12),
              _statusFooter(context),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: wide ? 24 : 16,
        title: wide
            ? Row(
                children: <Widget>[
                  Text(
                    'Çalışma alanım',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _dateFmt.format(DateTime.now()),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              )
            : const SizedBox(width: 130, child: Brand()),
        actions: <Widget>[
          if (store.isAdmin)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: () => productDialog(context, store),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Ürün ekle'),
              ),
            ),
          IconButton(
            tooltip: store.dark ? 'Açık tema' : 'Koyu tema',
            onPressed: () => store.toggleDark(!store.dark),
            icon: Icon(
              store.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
          IconButton(
            tooltip: store.notificationsEnabled
                ? 'Bildirimler açık'
                : 'Bildirimler kapalı',
            onPressed: () => runAction(
              context,
              () => store.setNotificationsEnabled(!store.notificationsEnabled),
              success: !store.notificationsEnabled
                  ? 'Düşük stok bildirimleri açıldı.'
                  : 'Düşük stok bildirimleri kapatıldı.',
            ),
            icon: Icon(
              store.notificationsEnabled
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined,
            ),
          ),
          const SizedBox(width: 8),
        ],
        bottom: store.busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: destinations
                  .map(
                    (d) => NavigationDestination(
                      icon: Icon(d.icon),
                      label: d.label,
                    ),
                  )
                  .toList(),
            ),
      body: wide
          ? Row(
              children: <Widget>[
                Material(
                  color: scheme.surface,
                  child: Container(
                    width: 236,
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(
                          color: scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Brand(),
                      const SizedBox(height: 24),
                      Text(
                        'ÇALIŞMA ALANI',
                        style: theme.textTheme.labelSmall?.copyWith(
                          letterSpacing: 1.1,
                          color: scheme.onSurface.withValues(alpha: 0.55),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < destinations.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: ListTile(
                            selected: _tab == i,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            selectedTileColor:
                                scheme.primary.withValues(alpha: 0.12),
                            leading: Icon(
                              destinations[i].icon,
                              color: _tab == i ? scheme.primary : null,
                            ),
                            title: Text(
                              destinations[i].label,
                              style: TextStyle(
                                fontWeight: _tab == i
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _tab == i ? scheme.primary : null,
                              ),
                            ),
                            onTap: () => setState(() => _tab = i),
                          ),
                        ),
                      const Spacer(),
                      const Divider(),
                      const SizedBox(height: 8),
                      Text(
                        store.user?['name']?.toString() ?? '',
                        style: theme.textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        store.isAdmin ? 'Yönetici' : 'Çalışan',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.65),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => store.logout(),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Çıkış yap'),
                      ),
                    ],
                  ),
                ),
                ),
                Expanded(child: content),
              ],
            )
          : content,
    );
  }

  Widget _statusFooter(BuildContext context) {
    final store = widget.store;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        Icon(
          store.cloudEnabled ? Icons.cloud_done_outlined : Icons.storage_rounded,
          size: 16,
          color: scheme.onSurface.withValues(alpha: 0.65),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${store.syncMessage}${store.pending.isNotEmpty ? ' • ${store.pending.length} bekleyen işlem' : ''}',
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (store.cloudEnabled)
          IconButton(
            tooltip: 'Şimdi senkronize et',
            iconSize: 18,
            onPressed: () => runAction(context, store.sync),
            icon: const Icon(Icons.sync_rounded),
          ),
      ],
    );
  }

  Widget _metricsGrid(
    BuildContext context,
    List<({String label, String value, Color? accent})> items,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w > 1000 ? 4 : (w > 450 ? 2 : 1);
        final cardWidth = (w - (cols - 1) * 16) / cols;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: items.map((item) {
            return SizedBox(
              width: cardWidth,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.label,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          item.value,
                          style: TextStyle(
                            fontSize: 29,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                            color: item.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _split(BuildContext context, Widget left, Widget right) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 800) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(flex: 3, child: left),
              const SizedBox(width: 20),
              Expanded(flex: 2, child: right),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            left,
            const SizedBox(height: 16),
            right,
          ],
        );
      },
    );
  }

  Widget _overviewPage(BuildContext context) {
    final store = widget.store;
    final inv = store.inventory;
    final theme = Theme.of(context);
    final now = DateTime.now();
    final monthStart = DateTime.utc(now.year, now.month, 1);
    final monthEnd = DateTime.utc(now.year, now.month + 1, 1);
    final monthEvents = inv.during(monthStart, monthEnd);
    final low = inv.lowStock;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Genel bakış', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 20),
        if (inv.products.isEmpty && !store.cloudEnabled && store.isAdmin) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: <Widget>[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Çalışma alanınız henüz boş',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Hızlıca incelemek için örnek ürünler ve başlangıç stokları yükleyebilirsiniz.',
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () => runAction(
                      context,
                      store.seedExample,
                      success: 'Örnek ürünler yüklendi.',
                    ),
                    child: const Text('Örnek ürünlerle keşfet'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
        _metricsGrid(
          context,
          <({String label, String value, Color? accent})>[
            (
              label: 'Toplam stok değeri',
              value: _currencyFmt.format(inv.totalValue),
              accent: null,
            ),
            (
              label: 'Ürün çeşidi',
              value: '${inv.products.length}',
              accent: null,
            ),
            (
              label: 'Düşük stok',
              value: '${low.length}',
              accent: low.isNotEmpty ? const Color(0xFFBE8228) : null,
            ),
            (
              label: 'Bu ay hareket',
              value: '${monthEvents.length}',
              accent: null,
            ),
          ],
        ),
        if (low.isNotEmpty) ...<Widget>[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF5B95B).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFFBE8228).withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFBC7B20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${low.length} ürün kritik stok sınırında veya altında.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: _goLowStock,
                  child: const Text('İncele'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        _split(
          context,
          _valueChartCard(context, inv, DateTime(now.year, now.month)),
          _consumptionChartCard(context, inv, DateTime(now.year, now.month)),
        ),
        const SizedBox(height: 20),
        _split(
          context,
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Son hareketler', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  _eventList(context, inv.events.take(5).toList()),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Son eklenen ürünler',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (inv.products.isEmpty)
                    const Text('Henüz ürün yok.')
                  else
                    ...inv.products.take(5).map((p) => _productTile(context, p)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _productsPage(BuildContext context) {
    final store = widget.store;
    final inv = store.inventory;
    final theme = Theme.of(context);
    final q = _query.trim().toLowerCase();

    final filtered = inv.products.where((p) {
      if (_filter == ProductFilter.low && inv.quantity(p.id) > p.threshold) {
        return false;
      }
      if (_filter == ProductFilter.frozen && !p.isFrozen) {
        return false;
      }
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();

    final history = store.searchHistory;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Ürünler', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _query = v),
          onSubmitted: (v) => store.addSearchTerm(v),
          decoration: InputDecoration(
            hintText: 'Ürün adı, stok kodu veya kategori ara...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
          ),
        ),
        if (history.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (final term in history)
                ActionChip(
                  label: Text(term),
                  onPressed: () {
                    _searchCtrl.text = term;
                    setState(() => _query = term);
                  },
                ),
              TextButton(
                onPressed: () => store.clearSearchHistory(),
                child: const Text('Geçmişi temizle'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: <Widget>[
            ChoiceChip(
              label: const Text('Tümü'),
              selected: _filter == ProductFilter.all,
              onSelected: (_) => setState(() => _filter = ProductFilter.all),
            ),
            ChoiceChip(
              label: const Text('Düşük stok'),
              selected: _filter == ProductFilter.low,
              onSelected: (_) => setState(() => _filter = ProductFilter.low),
            ),
            ChoiceChip(
              label: const Text('Dondurulanlar'),
              selected: _filter == ProductFilter.frozen,
              onSelected: (_) => setState(() => _filter = ProductFilter.frozen),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: filtered.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Kriterlere uygun ürün bulunamadı.')),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 650) {
                        return Column(
                          children: filtered
                              .map((p) => _productTile(context, p))
                              .toList(),
                        );
                      }
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: constraints.maxWidth,
                          ),
                          child: DataTable(
                            columns: const <DataColumn>[
                              DataColumn(label: Text('ÜRÜN')),
                              DataColumn(label: Text('STOK')),
                              DataColumn(label: Text('MALİYET')),
                              DataColumn(label: Text('DURUM')),
                              DataColumn(label: Text('KRİTİK SINIR')),
                              DataColumn(label: Text('YÖNETİCİ MESAJI')),
                              DataColumn(label: Text('İŞLEM')),
                            ],
                            rows: filtered.map((p) {
                              final qty = inv.quantity(p.id);
                              final low = qty <= p.threshold;
                              return DataRow(
                                cells: <DataCell>[
                                  DataCell(
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: <Widget>[
                                        Text(
                                          p.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          '${p.sku} • ${p.category}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                    onTap: () => details(context, store, p.id),
                                  ),
                                  DataCell(Text('${_numFmt.format(qty)} ${p.unit}')),
                                  DataCell(Text(_currencyFmt.format(p.cost))),
                                  DataCell(_statusChip(p, low)),
                                  DataCell(
                                    Text('${_numFmt.format(p.threshold)} ${p.unit}'),
                                  ),
                                  DataCell(
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 180,
                                      ),
                                      child: Text(
                                        p.adminMessage.isEmpty
                                            ? '-'
                                            : p.adminMessage,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        IconButton(
                                          tooltip: 'Detay',
                                          icon: const Icon(
                                            Icons.visibility_outlined,
                                          ),
                                          onPressed: () =>
                                              details(context, store, p.id),
                                        ),
                                        IconButton(
                                          tooltip: p.isFrozen
                                              ? 'İşlemler donduruldu'
                                              : 'Stok hareketi',
                                          icon: const Icon(
                                            Icons.swap_vert_rounded,
                                          ),
                                          onPressed: p.isFrozen
                                              ? null
                                              : () => movementDialog(
                                                    context,
                                                    store,
                                                    p.id,
                                                  ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _statusChip(Product p, bool low) {
    if (p.isFrozen) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          '⛔ Donduruldu',
          style: TextStyle(
            color: Colors.red,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      );
    }
    if (low) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Kritik stok',
          style: TextStyle(
            color: Color(0xFFBC7B20),
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.teal.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Text(
        'Yeterli',
        style: TextStyle(
          color: Colors.teal,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _productTile(BuildContext context, Product p) {
    final store = widget.store;
    final qty = store.inventory.quantity(p.id);
    final low = qty <= p.threshold;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      onTap: () => details(context, store, p.id),
      title: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              p.name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: p.isFrozen ? Colors.red : null,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          _statusChip(p, low),
        ],
      ),
      subtitle: Text('${p.sku} • ${_currencyFmt.format(p.cost)}'),
      trailing: Text(
        '${_numFmt.format(qty)} ${p.unit}',
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: low ? const Color(0xFFBC7B20) : null,
        ),
      ),
    );
  }

  Widget _monthPicker(BuildContext context) {
    final now = DateTime.now();
    final isCurrentMonth =
        _month.year == now.year && _month.month == now.month;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          onPressed: () => _changeMonth(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Text(
          _monthFmt.format(_month),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        IconButton(
          onPressed: isCurrentMonth ? null : () => _changeMonth(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }

  Widget _eventsPage(BuildContext context) {
    final inv = widget.store.inventory;
    final start = DateTime.utc(_month.year, _month.month, 1);
    final end = DateTime.utc(_month.year, _month.month + 1, 1);
    final list = inv.during(start, end)
      ..sort((a, b) => b.at.compareTo(a.at));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: <Widget>[
            Text('Hareketler', style: Theme.of(context).textTheme.headlineLarge),
            _monthPicker(context),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _eventList(context, list),
          ),
        ),
      ],
    );
  }

  Widget _eventList(BuildContext context, List<StockEvent> list) {
    if (list.isEmpty) {
      return const Text('Bu dönemde kayıtlı hareket yok.');
    }
    return Column(
      children: list.map((e) {
        final isIn = e.kind == 'in';
        final isOut = e.kind == 'out';
        final color = isIn
            ? Colors.teal
            : (isOut ? Colors.orange : Colors.blueGrey);
        final icon = isIn
            ? Icons.south_west_rounded
            : (isOut ? Icons.north_east_rounded : Icons.edit_note_rounded);
        final deltaText = e.delta == 0
            ? _currencyFmt.format(e.valueDelta)
            : '${e.delta > 0 ? '+' : ''}${_numFmt.format(e.delta)}';
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.1),
            child: Icon(icon, color: color, size: 18),
          ),
          title: Text(
            e.productName,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${e.note} • ${e.actorName} • ${_dateTimeFmt.format(e.at.toLocal())}',
          ),
          trailing: Text(
            deltaText,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: isIn ? Colors.teal : (isOut ? Colors.orange : null),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _reportsPage(BuildContext context) {
    final inv = widget.store.inventory;
    final theme = Theme.of(context);
    final start = DateTime.utc(_month.year, _month.month, 1);
    final end = DateTime.utc(_month.year, _month.month + 1, 1);
    final events = inv.during(start, end);
    final opening = inv.valueAt(start);
    final closing = inv.valueAt(end);
    var ins = 0.0;
    var outs = 0.0;
    for (final e in events) {
      if (e.kind == 'in') ins += e.valueDelta;
      if (e.kind == 'out') outs += -e.valueDelta;
    }
    final now = DateTime.now().toUtc();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            Text('Raporlar', style: theme.textTheme.headlineLarge),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                _monthPicker(context),
                OutlinedButton.icon(
                  onPressed: () => runAction(
                    context,
                    () => exportCsvReport(inv, _month),
                    success: 'CSV raporu indirildi.',
                  ),
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text('CSV indir'),
                ),
                FilledButton.icon(
                  onPressed: () => runAction(
                    context,
                    () => exportExcelReport(inv, _month),
                    success: 'Excel raporu indirildi.',
                  ),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Excel indir'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        _metricsGrid(
          context,
          <({String label, String value, Color? accent})>[
            (label: 'Açılış değeri', value: _currencyFmt.format(opening), accent: null),
            (label: 'Stok girişleri', value: _currencyFmt.format(ins), accent: Colors.teal),
            (label: 'Stok çıkışları', value: _currencyFmt.format(outs), accent: Colors.orange),
            (label: 'Kapanış değeri', value: _currencyFmt.format(closing), accent: null),
          ],
        ),
        const SizedBox(height: 20),
        _split(
          context,
          _valueChartCard(context, inv, _month),
          _consumptionChartCard(context, inv, _month),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Tahmini stok tükenme tarihleri',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (inv.products.isEmpty)
                  const Text('Henüz ürün yok.')
                else
                  ...inv.products.map((p) {
                    final qty = inv.quantity(p.id);
                    final avg = inv.averageDaily(p, now);
                    final dep = inv.depletion(p, now);
                    final trailing = qty <= 0
                        ? 'Stok tükendi'
                        : (dep == null
                            ? 'Yeterli veri yok'
                            : _dateFmt.format(dep.toLocal()));
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(p.name),
                      subtitle: Text(
                        'Günlük ort: ${_numFmt.format(avg)} ${p.unit}',
                      ),
                      trailing: Text(
                        trailing,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _valueChartCard(
    BuildContext context,
    Inventory inv,
    DateTime month,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final lastDay = (month.year == now.year && month.month == now.month)
        ? now.day
        : daysInMonth;

    final spots = <FlSpot>[];
    for (var day = 1; day <= lastDay; day++) {
      final dayEnd = DateTime.utc(month.year, month.month, day + 1);
      final val = math.max(0.0, inv.valueAt(dayEnd));
      spots.add(FlSpot(day.toDouble(), val));
    }
    final compactFmt = NumberFormat.compact(locale: 'tr_TR');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Stok değeri', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            SizedBox(
              height: 235,
              child: spots.isEmpty
                  ? const Center(child: Text('Veri yok'))
                  : LineChart(
                      LineChartData(
                        minY: 0,
                        gridData: const FlGridData(
                          show: true,
                          drawVerticalLine: false,
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 52,
                              getTitlesWidget: (v, _) => Text(
                                compactFmt.format(v),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: math.max(1, (lastDay / 5).floorToDouble()),
                              getTitlesWidget: (v, _) => Text(
                                '${v.toInt()}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                        ),
                        lineTouchData: LineTouchData(
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipItems: (items) => items.map((spot) {
                              return LineTooltipItem(
                                '${spot.x.toInt()}. gün\n${_currencyFmt.format(spot.y)}',
                                TextStyle(
                                  color: scheme.onPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        lineBarsData: <LineChartBarData>[
                          LineChartBarData(
                            spots: spots,
                            isCurved: false,
                            color: scheme.primary,
                            barWidth: 3,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  scheme.primary.withValues(alpha: 0.22),
                                  scheme.primary.withValues(alpha: 0.01),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _consumptionChartCard(
    BuildContext context,
    Inventory inv,
    DateTime month,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final start = DateTime.utc(month.year, month.month, 1);
    final end = DateTime.utc(month.year, month.month + 1, 1);

    final top = inv.products
        .map((p) => (product: p, used: inv.consumption(p.id, start, end)))
        .where((e) => e.used > 0)
        .toList()
      ..sort((a, b) => b.used.compareTo(a.used));
    final top5 = top.take(5).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'En çok tüketilenler',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            if (top5.isEmpty)
              const SizedBox(
                height: 150,
                child: Center(child: Text('Bu dönem tüketim kaydı yok.')),
              )
            else ...<Widget>[
              SizedBox(
                height: 150,
                child: BarChart(
                  BarChartData(
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(
                      topTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                    ),
                    barGroups: <BarChartGroupData>[
                      for (var i = 0; i < top5.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: <BarChartRodData>[
                            BarChartRodData(
                              toY: top5[i].used,
                              width: 28,
                              borderRadius: BorderRadius.circular(5),
                              color: scheme.primary.withValues(
                                alpha: math.max(0.2, 1.0 - i * 0.13),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final item in top5)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          item.product.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${_numFmt.format(item.used)} ${item.product.unit}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _settingsPage(BuildContext context) {
    final store = widget.store;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Ayarlar', style: theme.textTheme.headlineLarge),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Tercihler', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: store.dark,
                  onChanged: (v) => store.toggleDark(v),
                  title: const Text('Koyu tema'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: store.notificationsEnabled,
                  onChanged: (v) => runAction(
                    context,
                    () => store.setNotificationsEnabled(v),
                  ),
                  title: const Text('Düşük stok bildirimleri'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Hesap ve çalışma alanı',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(store.user?['name']?.toString() ?? ''),
                  subtitle: Text(
                    '${store.user?['email'] ?? ''} • ${store.isAdmin ? 'Yönetici' : 'Çalışan'}',
                  ),
                ),
                Text(
                  store.cloudEnabled
                      ? 'Bulut modu etkin (Supabase senkronizasyonu)'
                      : 'Yerel mod (Veriler cihazda saklanır)',
                  style: theme.textTheme.bodyMedium,
                ),
                if (store.cloudEnabled) ...<Widget>[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => runAction(
                          context,
                          store.sync,
                          success: 'Senkronizasyon tamamlandı.',
                        ),
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Şimdi senkronize et'),
                      ),
                      if (store.pending.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => runAction(
                            context,
                            store.useServerSnapshot,
                            success: 'Sunucu verisi alındı.',
                          ),
                          icon: const Icon(Icons.restore_rounded, size: 18),
                          label: const Text(
                            'Bekleyenleri iptal et ve sunucu verisini al',
                          ),
                        ),
                    ],
                  ),
                ],
                if (!store.cloudEnabled && store.isAdmin) ...<Widget>[
                  const Divider(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Yerel kullanıcılar',
                        style: theme.textTheme.titleMedium,
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _createStaffDialog(context, store),
                        icon: const Icon(Icons.person_add_outlined, size: 18),
                        label: const Text('Çalışan ekle'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...store.accounts.map(
                    (a) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(a['name']?.toString() ?? ''),
                      subtitle: Text(a['email']?.toString() ?? ''),
                      trailing: Text(
                        a['role'] == 'admin' ? 'Yönetici' : 'Çalışan',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => store.logout(),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Hesaptan çıkış yap'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Widget productNotice(Product p) {
  if (!p.isFrozen && p.adminMessage.trim().isEmpty) {
    return const SizedBox.shrink();
  }
  final isFrozen = p.isFrozen;
  final color = isFrozen ? Colors.red : Colors.amber;
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (isFrozen)
          const Text(
            '⛔ STOK İŞLEMLERİ DONDURULDU',
            style: TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.w800,
            ),
          ),
        if (p.adminMessage.trim().isNotEmpty) ...<Widget>[
          if (isFrozen) const SizedBox(height: 6),
          Text(
            p.adminMessage,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ],
      ],
    ),
  );
}

Future<void> details(
  BuildContext context,
  AppStore store,
  String productId,
) {
  return managedDialog<void>(
    context: context,
    builder: (ctx) {
      return ListenableBuilder(
        listenable: store,
        builder: (ctx, _) {
          final idx = store.products.indexWhere((e) => e.id == productId);
          if (idx < 0) {
            return const AlertDialog(content: Text('Ürün bulunamadı.'));
          }
          final p = store.products[idx];
          final qty = store.inventory.quantity(p.id);
          return AlertDialog(
            title: Text(p.name),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    productNotice(p),
                    if (p.isFrozen || p.adminMessage.trim().isNotEmpty)
                      const SizedBox(height: 12),
                    Text('Stok kodu: ${p.sku}'),
                    Text('Kategori: ${p.category}'),
                    Text('Mevcut stok: ${_numFmt.format(qty)} ${p.unit}'),
                    Text('Birim alış maliyeti: ${_currencyFmt.format(p.cost)}'),
                    Text('Toplam değer: ${_currencyFmt.format(qty * p.cost)}'),
                    Text(
                      'Kritik sınır: ${_numFmt.format(p.threshold)} ${p.unit}',
                    ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              if (store.isAdmin)
                TextButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    productDialog(context, store, existing: p);
                  },
                  child: const Text('Düzenle'),
                ),
              FilledButton(
                onPressed: p.isFrozen
                    ? null
                    : () {
                        Navigator.of(ctx).pop();
                        movementDialog(context, store, p.id);
                      },
                child: Text(
                  p.isFrozen ? 'İşlemler donduruldu' : 'Stok hareketi',
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Kapat'),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<void> movementDialog(
  BuildContext context,
  AppStore store,
  String productId,
) async {
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var outgoing = !store.isAdmin;
  String? error;

  await managedDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return ListenableBuilder(
            listenable: store,
            builder: (ctx, _) {
              final idx = store.products.indexWhere((e) => e.id == productId);
              if (idx < 0) {
                return const AlertDialog(content: Text('Ürün bulunamadı.'));
              }
              final p = store.products[idx];
              final qty = store.inventory.quantity(p.id);

              return AlertDialog(
                title: Text(store.isAdmin ? 'Stok hareketi' : 'Stok çıkışı'),
                content: SizedBox(
                  width: 400,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          '${p.name} • Mevcut: ${_numFmt.format(qty)} ${p.unit}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 12),
                        productNotice(p),
                        if (p.isFrozen || p.adminMessage.trim().isNotEmpty)
                          const SizedBox(height: 12),
                        if (store.isAdmin) ...<Widget>[
                          SegmentedButton<bool>(
                            segments: const <ButtonSegment<bool>>[
                              ButtonSegment<bool>(
                                value: false,
                                label: Text('Stok girişi'),
                              ),
                              ButtonSegment<bool>(
                                value: true,
                                label: Text('Stok çıkışı'),
                              ),
                            ],
                            selected: <bool>{outgoing},
                            onSelectionChanged: (s) =>
                                setState(() => outgoing = s.first),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Miktar (${p.unit})',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: noteCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Açıklama (isteğe bağlı)',
                          ),
                        ),
                        if (error != null) ...<Widget>[
                          const SizedBox(height: 10),
                          Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(ctx).colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                actions: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('İptal'),
                  ),
                  FilledButton(
                    onPressed: p.isFrozen
                        ? null
                        : () async {
                            final parsed = parseNumber(amountCtrl.text);
                            if (parsed == null) {
                              setState(
                                () => error = 'Geçerli bir miktar girin.',
                              );
                              return;
                            }
                            try {
                              await store.move(
                                productId: p.id,
                                amount: parsed,
                                outgoing: outgoing,
                                note: noteCtrl.text,
                              );
                              if (ctx.mounted) {
                                Navigator.of(ctx).pop();
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setState(
                                  () => error = e
                                      .toString()
                                      .replaceFirst('Bad state: ', ''),
                                );
                              }
                            }
                          },
                    child: Text(
                      p.isFrozen ? 'İşlemler donduruldu' : 'Kaydet',
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );

  amountCtrl.dispose();
  noteCtrl.dispose();
}

Future<void> productDialog(
  BuildContext context,
  AppStore store, {
  Product? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final skuCtrl = TextEditingController(text: existing?.sku ?? '');
  final catCtrl = TextEditingController(text: existing?.category ?? '');
  final costCtrl = TextEditingController(
    text: existing != null ? existing.cost.toString() : '',
  );
  final threshCtrl = TextEditingController(
    text: existing != null ? existing.threshold.toString() : '',
  );
  final msgCtrl = TextEditingController(text: existing?.adminMessage ?? '');
  var unit = existing?.unit ?? defaultUnits.first;
  var isFrozen = existing?.isFrozen ?? false;
  final unitOptions = <String>{
    ...defaultUnits,
    if (existing != null && existing.unit.isNotEmpty) existing.unit,
  }.toList();
  final existingQty =
      existing != null ? store.inventory.quantity(existing.id) : 0.0;
  final unitLocked = existing != null && existingQty != 0;
  String? error;

  await managedDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: Text(existing == null ? 'Yeni ürün' : 'Ürünü düzenle'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Ürün adı'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: skuCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Stok kodu (SKU)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: catCtrl,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: unit,
                      decoration: InputDecoration(
                        labelText: 'Stok birimi',
                        helperText: unitLocked
                            ? 'Stok sıfır değilken birim değiştirilemez.'
                            : null,
                      ),
                      items: unitOptions
                          .map(
                            (u) => DropdownMenuItem<String>(
                              value: u,
                              child: Text(u),
                            ),
                          )
                          .toList(),
                      onChanged: unitLocked
                          ? null
                          : (v) {
                              if (v != null) setState(() => unit = v);
                            },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: costCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Birim alış maliyeti (₺)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: threshCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Kritik sınır',
                        helperText:
                            'Kritik sınır seçilen "$unit" birimi cinsinden değerlendirilir.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: msgCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Yönetici mesajı',
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: isFrozen,
                      onChanged: (v) => setState(() => isFrozen = v),
                      title: const Text('Stok işlemlerini dondur'),
                    ),
                    if (error != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('İptal'),
              ),
              FilledButton(
                onPressed: () async {
                  final cost = parseNumber(costCtrl.text);
                  final threshold = parseNumber(threshCtrl.text);
                  if (cost == null || threshold == null) {
                    setState(
                      () => error = 'Maliyet ve kritik sınır sayı olmalıdır.',
                    );
                    return;
                  }
                  final draft = Product(
                    id: existing?.id ?? _uuid.v4(),
                    name: nameCtrl.text,
                    sku: skuCtrl.text,
                    category: catCtrl.text,
                    unit: unit,
                    cost: cost,
                    threshold: threshold,
                    createdAt: existing?.createdAt ?? DateTime.now().toUtc(),
                    revision: existing?.revision,
                    adminMessage: msgCtrl.text.trim(),
                    isFrozen: isFrozen,
                  );
                  try {
                    await store.saveProduct(draft);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  } catch (e) {
                    if (ctx.mounted) {
                      setState(
                        () => error = e.toString().replaceFirst('Bad state: ', ''),
                      );
                    }
                  }
                },
                child: const Text('Kaydet'),
              ),
            ],
          );
        },
      );
    },
  );

  nameCtrl.dispose();
  skuCtrl.dispose();
  catCtrl.dispose();
  costCtrl.dispose();
  threshCtrl.dispose();
  msgCtrl.dispose();
}

Future<void> _createStaffDialog(BuildContext context, AppStore store) async {
  final nameCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  String? error;

  await managedDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: const Text('Çalışan ekle'),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Ad soyad'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailCtrl,
                      decoration: const InputDecoration(labelText: 'E-posta'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Parola'),
                    ),
                    if (error != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('İptal'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    await store.createAccount(
                      name: nameCtrl.text,
                      email: emailCtrl.text,
                      password: passCtrl.text,
                      role: 'staff',
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  } catch (e) {
                    if (ctx.mounted) {
                      setState(
                        () => error = e.toString().replaceFirst('Bad state: ', ''),
                      );
                    }
                  }
                },
                child: const Text('Oluştur'),
              ),
            ],
          );
        },
      );
    },
  );

  nameCtrl.dispose();
  emailCtrl.dispose();
  passCtrl.dispose();
}
