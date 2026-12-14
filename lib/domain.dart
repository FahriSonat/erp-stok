// Saf Dart domain modelleri, hesaplamalar ve doğrulayıcılar.
// Flutter, Hive veya Supabase bağımlılığı içermez.

const List<String> defaultUnits = <String>['adet', 'kg', 'lt', 'gram'];

double? parseNumber(String text) {
  final normalized = text.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  return double.tryParse(normalized);
}

DateTime _parseUtcDate(dynamic value) {
  if (value is DateTime) return value.toUtc();
  if (value is String && value.isNotEmpty) {
    return DateTime.parse(value).toUtc();
  }
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.sku,
    required this.category,
    required this.unit,
    required this.cost,
    required this.threshold,
    required this.createdAt,
    this.revision,
    this.adminMessage = '',
    this.isFrozen = false,
  });

  final String id;
  final String name;
  final String sku;
  final String category;
  final String unit;
  final double cost;
  final double threshold;
  final DateTime createdAt;
  final String? revision;
  final String adminMessage;
  final bool isFrozen;

  Product copyWith({
    String? id,
    String? name,
    String? sku,
    String? category,
    String? unit,
    double? cost,
    double? threshold,
    DateTime? createdAt,
    String? revision,
    bool clearRevision = false,
    String? adminMessage,
    bool? isFrozen,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      category: category ?? this.category,
      unit: unit ?? this.unit,
      cost: cost ?? this.cost,
      threshold: threshold ?? this.threshold,
      createdAt: createdAt ?? this.createdAt,
      revision: clearRevision ? null : (revision ?? this.revision),
      adminMessage: adminMessage ?? this.adminMessage,
      isFrozen: isFrozen ?? this.isFrozen,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'sku': sku,
      'category': category,
      'unit': unit,
      'cost': cost,
      'threshold': threshold,
      'createdAt': createdAt.toUtc().toIso8601String(),
      if (revision != null) 'revision': revision,
      'adminMessage': adminMessage,
      'isFrozen': isFrozen,
    };
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      sku: json['sku'] as String? ?? '',
      category: json['category'] as String? ?? '',
      unit: json['unit'] as String? ?? 'adet',
      cost: (json['cost'] as num?)?.toDouble() ?? 0.0,
      threshold: (json['threshold'] as num?)?.toDouble() ?? 0.0,
      createdAt: _parseUtcDate(json['createdAt']),
      revision: json['revision'] as String?,
      adminMessage: json['adminMessage'] as String? ?? '',
      isFrozen: json['isFrozen'] as bool? ?? false,
    );
  }
}

class StockEvent {
  const StockEvent({
    required this.id,
    required this.productId,
    required this.productName,
    required this.actorId,
    required this.actorName,
    required this.kind,
    required this.note,
    required this.delta,
    required this.valueDelta,
    required this.at,
    this.deviceAt,
  });

  final String id;
  final String productId;
  final String productName;
  final String actorId;
  final String actorName;
  final String kind; // 'create' | 'edit' | 'in' | 'out'
  final String note;
  final double delta;
  final double valueDelta;
  final DateTime at;
  final DateTime? deviceAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'productId': productId,
      'productName': productName,
      'actorId': actorId,
      'actorName': actorName,
      'kind': kind,
      'note': note,
      'delta': delta,
      'valueDelta': valueDelta,
      'at': at.toUtc().toIso8601String(),
      if (deviceAt != null) 'deviceAt': deviceAt!.toUtc().toIso8601String(),
    };
  }

  factory StockEvent.fromJson(Map<String, dynamic> json) {
    final rawDeviceAt = json['deviceAt'];
    return StockEvent(
      id: json['id'] as String? ?? '',
      productId: json['productId'] as String? ?? '',
      productName: json['productName'] as String? ?? '',
      actorId: json['actorId'] as String? ?? '',
      actorName: json['actorName'] as String? ?? '',
      kind: json['kind'] as String? ?? 'edit',
      note: json['note'] as String? ?? '',
      delta: (json['delta'] as num?)?.toDouble() ?? 0.0,
      valueDelta: (json['valueDelta'] as num?)?.toDouble() ?? 0.0,
      at: _parseUtcDate(json['at']),
      deviceAt: rawDeviceAt is String && rawDeviceAt.isNotEmpty
          ? DateTime.parse(rawDeviceAt).toUtc()
          : null,
    );
  }
}

void validateProduct(Product product) {
  if (product.name.trim().isEmpty) {
    throw StateError('Ürün adı boş olamaz.');
  }
  if (product.sku.trim().isEmpty) {
    throw StateError('Stok kodu (SKU) boş olamaz.');
  }
  if (product.unit.trim().isEmpty) {
    throw StateError('Stok birimi boş olamaz.');
  }
  if (!product.cost.isFinite || product.cost < 0) {
    throw StateError('Birim alış maliyeti sıfırdan küçük veya geçersiz olamaz.');
  }
  if (!product.threshold.isFinite || product.threshold < 0) {
    throw StateError('Kritik sınır sıfırdan küçük veya geçersiz olamaz.');
  }
}

void validateMovement(double amount, double available, bool outgoing) {
  if (!amount.isFinite || amount <= 0) {
    throw StateError('Miktar sıfırdan büyük ve geçerli bir sayı olmalıdır.');
  }
  if (outgoing && amount > available) {
    throw StateError(
      'Yetersiz stok. Mevcut stoktan fazla çıkış yapılamaz.',
    );
  }
}

class Inventory {
  const Inventory({
    required this.products,
    required this.events,
  });

  final List<Product> products;
  final List<StockEvent> events;

  double quantity(String productId) {
    var total = 0.0;
    for (final e in events) {
      if (e.productId == productId) {
        total += e.delta;
      }
    }
    return total;
  }

  double get totalValue {
    var total = 0.0;
    for (final p in products) {
      total += quantity(p.id) * p.cost;
    }
    return total;
  }

  List<Product> get lowStock {
    return products.where((p) => quantity(p.id) <= p.threshold).toList();
  }

  List<StockEvent> during(DateTime start, DateTime end) {
    return events
        .where((e) => !e.at.isBefore(start) && e.at.isBefore(end))
        .toList();
  }

  double consumption(String productId, DateTime start, DateTime end) {
    var total = 0.0;
    for (final e in during(start, end)) {
      if (e.productId == productId && e.kind == 'out') {
        total += -e.delta;
      }
    }
    return total;
  }

  double averageDaily(Product p, DateTime now) {
    final start30 = now.subtract(const Duration(days: 30));
    final windowStart = p.createdAt.isAfter(start30) ? p.createdAt : start30;
    final elapsedDays =
        now.difference(windowStart).inMilliseconds / Duration.millisecondsPerDay;
    final days = elapsedDays.clamp(1.0, 30.0);
    return consumption(p.id, windowStart, now) / days;
  }

  DateTime? depletion(Product p, DateTime now) {
    final qty = quantity(p.id);
    if (qty <= 0) return now;
    final avg = averageDaily(p, now);
    if (!avg.isFinite || avg <= 0) return null;
    final rawDays = qty / avg;
    if (!rawDays.isFinite || rawDays > 36500) return null;
    return now.add(Duration(days: rawDays.ceil()));
  }

  double valueAt(DateTime end) {
    var total = 0.0;
    for (final e in events) {
      if (e.at.isBefore(end)) {
        total += e.valueDelta;
      }
    }
    return total;
  }
}
