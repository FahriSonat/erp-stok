import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_saver/file_saver.dart';
import 'package:intl/intl.dart';

import 'domain.dart';

class ReportTable {
  const ReportTable({
    required this.name,
    required this.headers,
    required this.rows,
  });

  final String name;
  final List<String> headers;
  final List<List<dynamic>> rows;
}

/// CSV ve Excel formül enjeksiyonuna karşı metin hücrelerini güvenli hale getirir.
String safeCell(dynamic value) {
  final text = value?.toString() ?? '';
  final trimmedLeft = text.trimLeft();
  if (trimmedLeft.isNotEmpty) {
    final first = trimmedLeft[0];
    if (first == '=' || first == '+' || first == '@' || first == '-') {
      return "'$text";
    }
  }
  return text;
}

String _csvQuote(dynamic value) {
  final safe = safeCell(value).replaceAll('"', '""');
  return '"$safe"';
}

List<ReportTable> reportTables(Inventory inventory, DateTime month) {
  final monthStart = DateTime.utc(month.year, month.month, 1);
  final monthEnd = DateTime.utc(month.year, month.month + 1, 1);
  final periodEvents = inventory.during(monthStart, monthEnd)
    ..sort((a, b) => b.at.compareTo(a.at));

  final openingValue = inventory.valueAt(monthStart);
  final closingValue = inventory.valueAt(monthEnd);
  var totalInValue = 0.0;
  var totalOutValue = 0.0;
  var totalEditValue = 0.0;
  for (final e in periodEvents) {
    if (e.kind == 'in') {
      totalInValue += e.valueDelta;
    } else if (e.kind == 'out') {
      totalOutValue += -e.valueDelta;
    } else if (e.kind == 'edit') {
      totalEditValue += e.valueDelta;
    }
  }

  final currencyFmt = NumberFormat.currency(
    locale: 'tr_TR',
    symbol: '₺',
    decimalDigits: 2,
  );
  final numFmt = NumberFormat.decimalPattern('tr_TR');
  final dateFmt = DateFormat('dd.MM.yyyy HH:mm', 'tr_TR');

  final summaryTable = ReportTable(
    name: 'Aylık Özet',
    headers: const <String>['Kalem', 'Değer'],
    rows: <List<dynamic>>[
      <dynamic>['Dönem', DateFormat('MMMM yyyy', 'tr_TR').format(month)],
      <dynamic>['Açılış Stok Değeri', currencyFmt.format(openingValue)],
      <dynamic>['Dönem Stok Girişleri', currencyFmt.format(totalInValue)],
      <dynamic>['Dönem Stok Çıkışları', currencyFmt.format(totalOutValue)],
      <dynamic>['Maliyet Düzeltmeleri', currencyFmt.format(totalEditValue)],
      <dynamic>['Kapanış Stok Değeri', currencyFmt.format(closingValue)],
      <dynamic>['Toplam Ürün Çeşidi', inventory.products.length],
      <dynamic>['Kritik Stoktaki Ürünler', inventory.lowStock.length],
    ],
  );

  final productsTable = ReportTable(
    name: 'Ürünler (Güncel)',
    headers: const <String>[
      'Ürün Adı',
      'Stok Kodu',
      'Kategori',
      'Mevcut Stok',
      'Birim',
      'Birim Alış Maliyeti',
      'Toplam Değer',
      'Kritik Sınır',
      'İşlem Durumu',
      'Yönetici Mesajı',
    ],
    rows: inventory.products.map((p) {
      final qty = inventory.quantity(p.id);
      return <dynamic>[
        p.name,
        p.sku,
        p.category,
        numFmt.format(qty),
        p.unit,
        currencyFmt.format(p.cost),
        currencyFmt.format(qty * p.cost),
        numFmt.format(p.threshold),
        p.isFrozen ? 'Donduruldu' : 'Aktif',
        p.adminMessage,
      ];
    }).toList(),
  );

  final eventsTable = ReportTable(
    name: 'Dönem Hareketleri',
    headers: const <String>[
      'Tarih (UTC)',
      'Ürün',
      'İşlem Türü',
      'Miktar Değişimi',
      'Değer Değişimi',
      'Kullanıcı',
      'Açıklama',
    ],
    rows: periodEvents.map((e) {
      final kindLabel = switch (e.kind) {
        'in' => 'Giriş',
        'out' => 'Çıkış',
        'create' => 'Oluşturma',
        _ => 'Düzenleme',
      };
      return <dynamic>[
        dateFmt.format(e.at.toLocal()),
        e.productName,
        kindLabel,
        numFmt.format(e.delta),
        currencyFmt.format(e.valueDelta),
        e.actorName,
        e.note,
      ];
    }).toList(),
  );

  final now = DateTime.now().toUtc();
  final consumptionRows = inventory.products.map((p) {
    final consumed = inventory.consumption(p.id, monthStart, monthEnd);
    final avg = inventory.averageDaily(p, now);
    final dep = inventory.depletion(p, now);
    final depLabel = dep == null
        ? 'Yeterli veri yok'
        : (inventory.quantity(p.id) <= 0
            ? 'Stok tükendi'
            : DateFormat('dd MMM yyyy', 'tr_TR').format(dep.toLocal()));
    return <dynamic>[
      p.name,
      p.sku,
      '${numFmt.format(consumed)} ${p.unit}',
      '${numFmt.format(avg)} ${p.unit}/gün',
      depLabel,
    ];
  }).toList();

  final consumptionTable = ReportTable(
    name: 'Dönem Tüketimi',
    headers: const <String>[
      'Ürün Adı',
      'Stok Kodu',
      'Dönem Tüketimi',
      'Günlük Ortalama (30g)',
      'Tahmini Tükenme',
    ],
    rows: consumptionRows,
  );

  return <ReportTable>[
    summaryTable,
    productsTable,
    eventsTable,
    consumptionTable,
  ];
}

String buildCsv(List<ReportTable> tables) {
  final buffer = StringBuffer('\uFEFF');
  for (var i = 0; i < tables.length; i++) {
    final table = tables[i];
    if (i > 0) {
      buffer.write('\r\n');
    }
    buffer.write('${_csvQuote(table.name)}\r\n');
    buffer.write('${table.headers.map(_csvQuote).join(';')}\r\n');
    for (final row in table.rows) {
      buffer.write('${row.map(_csvQuote).join(';')}\r\n');
    }
  }
  return buffer.toString();
}

Uint8List buildExcelBytes(List<ReportTable> tables) {
  final workbook = Excel.createExcel();
  final headerStyle = CellStyle(bold: true);

  for (final table in tables) {
    final sheet = workbook[table.name];
    for (var col = 0; col < table.headers.length; col++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0),
      );
      cell.value = TextCellValue(safeCell(table.headers[col]));
      cell.cellStyle = headerStyle;
      sheet.setColumnWidth(col, 24);
    }

    for (var r = 0; r < table.rows.length; r++) {
      final row = table.rows[r];
      for (var c = 0; c < row.length; c++) {
        final raw = row[c];
        final cell = sheet.cell(
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1),
        );
        if (raw is int) {
          cell.value = IntCellValue(raw);
        } else if (raw is double) {
          cell.value = DoubleCellValue(raw);
        } else {
          cell.value = TextCellValue(safeCell(raw));
        }
      }
    }
  }

  workbook.delete('Sheet1');
  final encoded = workbook.encode();
  return Uint8List.fromList(encoded ?? <int>[]);
}

Future<void> exportCsvReport(Inventory inventory, DateTime month) async {
  final tables = reportTables(inventory, month);
  final csv = buildCsv(tables);
  final bytes = Uint8List.fromList(utf8.encode(csv));
  final stamp = DateFormat('yyyy_MM').format(month);
  await FileSaver.instance.saveAs(
    name: 'stok_pilot_rapor_$stamp',
    bytes: bytes,
    fileExtension: 'csv',
    mimeType: MimeType.csv,
  );
}

Future<void> exportExcelReport(Inventory inventory, DateTime month) async {
  final tables = reportTables(inventory, month);
  final bytes = buildExcelBytes(tables);
  final stamp = DateFormat('yyyy_MM').format(month);
  await FileSaver.instance.saveAs(
    name: 'stok_pilot_rapor_$stamp',
    bytes: bytes,
    fileExtension: 'xlsx',
    mimeType: MimeType.microsoftExcel,
  );
}
