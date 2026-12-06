import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'partner_models.dart';

/// Platform abstraction for saving and sharing generated `.xlsx` reports.
abstract class PartnerExcelSaver {
  Future<String?> saveAndShare({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  });
}

class PlatformPartnerExcelSaver implements PartnerExcelSaver {
  const PlatformPartnerExcelSaver();

  @override
  Future<String?> saveAndShare({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  }) async {
    final safeName = fileName.endsWith('.xlsx') ? fileName : '$fileName.xlsx';
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: subject ?? safeName,
      ),
    );
    return file.path;
  }
}

final partnerExcelSaverProvider = Provider<PartnerExcelSaver>(
  (ref) => const PlatformPartnerExcelSaver(),
);

class _UserExportStats {
  const _UserExportStats({
    required this.totalOrders,
    required this.deliveredCount,
    required this.pendingCount,
    required this.cancelledCount,
    required this.totalDeliveryFees,
    required this.totalSales,
    required this.totalWithFees,
    required this.qareeblakCount,
    required this.qareeblakDeliveredCount,
    required this.qareeblakFees,
    required this.qareeblakSales,
    required this.manualCount,
    required this.manualDeliveredCount,
    required this.manualFees,
    required this.manualSales,
    required this.whatsappCount,
    required this.whatsappDeliveredCount,
    required this.whatsappFees,
    required this.whatsappSales,
  });

  final int totalOrders;
  final int deliveredCount;
  final int pendingCount;
  final int cancelledCount;
  final double totalDeliveryFees;
  final double totalSales;
  final double totalWithFees;

  final int qareeblakCount;
  final int qareeblakDeliveredCount;
  final double qareeblakFees;
  final double qareeblakSales;

  final int manualCount;
  final int manualDeliveredCount;
  final double manualFees;
  final double manualSales;

  final int whatsappCount;
  final int whatsappDeliveredCount;
  final double whatsappFees;
  final double whatsappSales;
}

_UserExportStats _computeUserExportStats(List<HalanOrderModel> orders) {
  final activeOrders = orders.where((o) => !o.isCancelled).toList();
  final delivered = activeOrders.where((o) => o.isDelivered).toList();
  final cancelled = orders.where((o) => o.isCancelled).toList();
  final pending = activeOrders.where((o) => !o.isDelivered).toList();

  double sumFees(List<HalanOrderModel> list) =>
      list.fold<double>(0, (sum, o) => sum + o.deliveryFee);

  double sumSales(List<HalanOrderModel> list) =>
      list.fold<double>(0, (sum, o) => sum + o.itemsSubtotal);

  final totalFees = sumFees(delivered);
  final totalSales = sumSales(delivered);

  List<HalanOrderModel> bySource(String src) => activeOrders
      .where((o) => normalizeHalanSource(o.source) == src)
      .toList();

  final qOrders = bySource('qareeblak');
  final qDelivered = qOrders.where((o) => o.isDelivered).toList();
  final mOrders = bySource('manual');
  final mDelivered = mOrders.where((o) => o.isDelivered).toList();
  final wOrders = bySource('whatsapp');
  final wDelivered = wOrders.where((o) => o.isDelivered).toList();

  return _UserExportStats(
    totalOrders: activeOrders.length,
    deliveredCount: delivered.length,
    pendingCount: pending.length,
    cancelledCount: cancelled.length,
    totalDeliveryFees: totalFees,
    totalSales: totalSales,
    totalWithFees: totalFees + totalSales,
    qareeblakCount: qOrders.length,
    qareeblakDeliveredCount: qDelivered.length,
    qareeblakFees: sumFees(qDelivered),
    qareeblakSales: sumSales(qDelivered),
    manualCount: mOrders.length,
    manualDeliveredCount: mDelivered.length,
    manualFees: sumFees(mDelivered),
    manualSales: sumSales(mDelivered),
    whatsappCount: wOrders.length,
    whatsappDeliveredCount: wDelivered.length,
    whatsappFees: sumFees(wDelivered),
    whatsappSales: sumSales(wDelivered),
  );
}

List<CellValue?> _statsCells(_UserExportStats s) => [
      IntCellValue(s.totalOrders),
      IntCellValue(s.deliveredCount),
      IntCellValue(s.pendingCount),
      IntCellValue(s.cancelledCount),
      DoubleCellValue(double.parse(s.totalDeliveryFees.toStringAsFixed(2))),
      DoubleCellValue(double.parse(s.totalSales.toStringAsFixed(2))),
      DoubleCellValue(double.parse(s.totalWithFees.toStringAsFixed(2))),
      IntCellValue(s.qareeblakCount),
      IntCellValue(s.qareeblakDeliveredCount),
      DoubleCellValue(double.parse(s.qareeblakFees.toStringAsFixed(2))),
      DoubleCellValue(double.parse(s.qareeblakSales.toStringAsFixed(2))),
      IntCellValue(s.manualCount),
      IntCellValue(s.manualDeliveredCount),
      DoubleCellValue(double.parse(s.manualFees.toStringAsFixed(2))),
      DoubleCellValue(double.parse(s.manualSales.toStringAsFixed(2))),
      IntCellValue(s.whatsappCount),
      IntCellValue(s.whatsappDeliveredCount),
      DoubleCellValue(double.parse(s.whatsappFees.toStringAsFixed(2))),
      DoubleCellValue(double.parse(s.whatsappSales.toStringAsFixed(2))),
    ];

List<CellValue?> _textRow(List<String> values) =>
    values.map<CellValue?>((v) => TextCellValue(v)).toList();

String _statusLabel(String rawStatus) {
  switch (rawStatus.trim()) {
    case 'pending':
      return 'قيد الانتظار';
    case 'assigned':
      return 'تم التعيين';
    case 'ready_for_pickup':
    case 'جاهز للاستلام':
      return 'جاهز للاستلام';
    case 'picked_up':
      return 'تم الاستلام';
    case 'in_transit':
    case 'in_progress':
    case 'out_for_delivery':
    case 'delivering':
      return 'في الطريق';
    case 'delivered':
    case 'تم التوصيل':
      return 'مكتمل';
    case 'cancelled':
    case 'ملغي':
    case 'deleted':
      return 'ملغي';
    default:
      return rawStatus;
  }
}

String _sourceLabel(String rawSource) {
  switch (normalizeHalanSource(rawSource)) {
    case 'qareeblak':
      return 'قريبلك';
    case 'whatsapp':
      return 'واتساب';
    default:
      return 'يدوي';
  }
}

String _formatDateTime(DateTime? dt) {
  if (dt == null) return '-';
  final local = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String _orderItemsSummary(HalanOrderModel order) {
  if (order.items.isNotEmpty) {
    return order.items
        .map((i) => '${i.name} × ${i.quantity}')
        .join('، ');
  }
  return order.notes?.isNotEmpty == true ? order.notes! : '-';
}

void _appendDetailedOrdersSection(
  Sheet sheet,
  List<HalanOrderModel> orders,
) {
  sheet.appendRow(_textRow([
    '═══════════════════════════════════════════════════════════════',
  ]));
  sheet.appendRow(_textRow(['تفاصيل جميع الطلبات']));
  sheet.appendRow(_textRow([
    '═══════════════════════════════════════════════════════════════',
  ]));
  sheet.appendRow([]);

  sheet.appendRow(_textRow([
    'رقم الطلب',
    'اسم العميل',
    'رقم العميل',
    'عنوان التوصيل',
    'الحالة',
    'المصدر',
    'المسؤول',
    'المندوب',
    'المنتجات',
    'سعر المنتجات (ج.م)',
    'رسوم التوصيل (ج.م)',
    'الإجمالي (ج.م)',
    'تاريخ الإنشاء',
  ]));

  for (final o in orders) {
    sheet.appendRow([
      TextCellValue(o.displayId),
      TextCellValue(o.customerName),
      TextCellValue(o.customerPhone),
      TextCellValue(o.deliveryAddress),
      TextCellValue(_statusLabel(o.status)),
      TextCellValue(_sourceLabel(o.source)),
      TextCellValue(o.supervisorName ?? '-'),
      TextCellValue(o.courierName ?? '-'),
      TextCellValue(_orderItemsSummary(o)),
      DoubleCellValue(double.parse(o.itemsSubtotal.toStringAsFixed(2))),
      DoubleCellValue(double.parse(o.deliveryFee.toStringAsFixed(2))),
      DoubleCellValue(double.parse(o.grandTotal.toStringAsFixed(2))),
      TextCellValue(_formatDateTime(o.createdAt)),
    ]);
  }
}

Excel _createWorkbookWithSheet(String sheetName) {
  final workbook = Excel.createExcel();
  if (workbook.tables.containsKey('Sheet1') && sheetName != 'Sheet1') {
    workbook.rename('Sheet1', sheetName);
  }
  workbook.setDefaultSheet(sheetName);
  return workbook;
}

/// Builds the Owner Team `.xlsx` report matching Web `OwnerTeamTab.tsx`.
Uint8List buildOwnerTeamWorkbookBytes({
  required List<HalanUserModel> supervisors,
  required List<HalanUserModel> couriers,
  required List<HalanOrderModel> orders,
  required List<CourierSessionModel> sessions,
  required String periodLabel,
  DateTime? exportedAt,
}) {
  const sheetName = 'تقرير الفريق';
  final workbook = _createWorkbookWithSheet(sheetName);
  final sheet = workbook[sheetName];
  final now = exportedAt ?? DateTime.now();

  sheet.appendRow(_textRow(['تقرير الفريق - $periodLabel']));
  sheet.appendRow(_textRow(['تاريخ التصدير: ${_formatDateTime(now)}']));
  sheet.appendRow([]);

  // ════════════════ SUPERVISORS SECTION ════════════════
  sheet.appendRow(_textRow([
    '═══════════════════════════════════════════════════════════════',
  ]));
  sheet.appendRow(_textRow(['قسم المسؤولين']));
  sheet.appendRow(_textRow([
    '═══════════════════════════════════════════════════════════════',
  ]));
  sheet.appendRow([]);

  sheet.appendRow(_textRow([
    'اسم المسؤول',
    'إجمالي الطلبات',
    'طلبات مكتملة',
    'طلبات معلقة',
    'طلبات ملغاة',
    'رسوم التوصيل (ج.م)',
    'مبيعات المنتجات (ج.م)',
    'الإجمالي الكلي (ج.م)',
    'طلبات قريبلك',
    'مكتملة قريبلك',
    'رسوم قريبلك',
    'مبيعات قريبلك',
    'طلبات يدوي',
    'مكتملة يدوي',
    'رسوم يدوي',
    'مبيعات يدوي',
    'طلبات واتساب',
    'مكتملة واتساب',
    'رسوم واتساب',
    'مبيعات واتساب',
  ]));

  for (final mgr in supervisors) {
    final mgrOrders = orders
        .where((o) => (o.supervisorId ?? '').trim() == mgr.id.trim())
        .toList();
    final stats = _computeUserExportStats(mgrOrders);
    sheet.appendRow([
      TextCellValue(mgr.name),
      ..._statsCells(stats),
    ]);
  }

  sheet.appendRow([]);
  sheet.appendRow([]);

  // ════════════════ COURIERS SECTION ════════════════
  sheet.appendRow(_textRow([
    '═══════════════════════════════════════════════════════════════',
  ]));
  sheet.appendRow(_textRow(['قسم المناديب']));
  sheet.appendRow(_textRow([
    '═══════════════════════════════════════════════════════════════',
  ]));
  sheet.appendRow([]);

  sheet.appendRow(_textRow([
    'اسم المندوب',
    'وقت بدء العمل',
    'إجمالي الطلبات',
    'طلبات مكتملة',
    'طلبات معلقة',
    'طلبات ملغاة',
    'رسوم التوصيل (ج.م)',
    'مبيعات المنتجات (ج.م)',
    'الإجمالي الكلي (ج.م)',
    'طلبات قريبلك',
    'مكتملة قريبلك',
    'رسوم قريبلك',
    'مبيعات قريبلك',
    'طلبات يدوي',
    'مكتملة يدوي',
    'رسوم يدوي',
    'مبيعات يدوي',
    'طلبات واتساب',
    'مكتملة واتساب',
    'رسوم واتساب',
    'مبيعات واتساب',
  ]));

  for (final drv in couriers) {
    final drvOrders =
        orders.where((o) => o.matchesCourier(drv.id)).toList();
    final stats = _computeUserExportStats(drvOrders);
    final drvSessions = sessions
        .where((s) => s.courierId.trim() == drv.id.trim())
        .toList()
      ..sort(
        (a, b) => (a.startedAt ?? DateTime(2100))
            .compareTo(b.startedAt ?? DateTime(2100)),
      );
    final firstSession = drvSessions.isNotEmpty && drvSessions.first.startedAt != null
        ? _formatDateTime(drvSessions.first.startedAt)
        : 'لم يتم تسجيل بدء عمل';

    sheet.appendRow([
      TextCellValue(drv.name),
      TextCellValue(firstSession),
      ..._statsCells(stats),
    ]);
  }

  sheet.appendRow([]);
  sheet.appendRow([]);

  // ════════════════ DETAILED ORDERS SECTION ════════════════
  _appendDetailedOrdersSection(sheet, orders);

  final encoded = workbook.encode();
  return Uint8List.fromList(encoded ?? const <int>[]);
}

/// Builds a dedicated `.xlsx` report for a Supervisor (`ManagerDetailsScreen`).
Uint8List buildManagerReportWorkbookBytes({
  required HalanUserModel manager,
  required List<HalanUserModel> supervisedCouriers,
  required List<HalanOrderModel> orders,
  required String periodLabel,
  DateTime? exportedAt,
}) {
  const sheetName = 'تقرير المشرف';
  final workbook = _createWorkbookWithSheet(sheetName);
  final sheet = workbook[sheetName];
  final now = exportedAt ?? DateTime.now();

  sheet.appendRow(_textRow(['تقرير المشرف: ${manager.name} ($periodLabel)']));
  sheet.appendRow(_textRow([
    'الهاتف: ${manager.phone ?? '-'}',
    'عدد المناديب التابعين: ${supervisedCouriers.length}',
    'تاريخ التصدير: ${_formatDateTime(now)}',
  ]));
  sheet.appendRow([]);

  sheet.appendRow(_textRow([
    'اسم المسؤول',
    'إجمالي الطلبات',
    'طلبات مكتملة',
    'طلبات معلقة',
    'طلبات ملغاة',
    'رسوم التوصيل (ج.م)',
    'مبيعات المنتجات (ج.م)',
    'الإجمالي الكلي (ج.م)',
    'طلبات قريبلك',
    'مكتملة قريبلك',
    'رسوم قريبلك',
    'مبيعات قريبلك',
    'طلبات يدوي',
    'مكتملة يدوي',
    'رسوم يدوي',
    'مبيعات يدوي',
    'طلبات واتساب',
    'مكتملة واتساب',
    'رسوم واتساب',
    'مبيعات واتساب',
  ]));
  sheet.appendRow([
    TextCellValue(manager.name),
    ..._statsCells(_computeUserExportStats(orders)),
  ]);
  sheet.appendRow([]);

  _appendDetailedOrdersSection(sheet, orders);

  final encoded = workbook.encode();
  return Uint8List.fromList(encoded ?? const <int>[]);
}

/// Builds a dedicated `.xlsx` report for a Courier (`DriverDetailsScreen`).
Uint8List buildDriverReportWorkbookBytes({
  required HalanUserModel driver,
  required List<HalanOrderModel> orders,
  required String periodLabel,
  DateTime? exportedAt,
}) {
  const sheetName = 'تقرير المندوب';
  final workbook = _createWorkbookWithSheet(sheetName);
  final sheet = workbook[sheetName];
  final now = exportedAt ?? DateTime.now();

  sheet.appendRow(_textRow(['تقرير المندوب: ${driver.name} ($periodLabel)']));
  sheet.appendRow(_textRow([
    'الهاتف: ${driver.phone ?? '-'}',
    'الحالة: ${driver.courierStatus}',
    'تاريخ التصدير: ${_formatDateTime(now)}',
  ]));
  sheet.appendRow([]);

  sheet.appendRow(_textRow([
    'اسم المندوب',
    'إجمالي الطلبات',
    'طلبات مكتملة',
    'طلبات معلقة',
    'طلبات ملغاة',
    'رسوم التوصيل (ج.م)',
    'مبيعات المنتجات (ج.م)',
    'الإجمالي الكلي (ج.م)',
    'طلبات قريبلك',
    'مكتملة قريبلك',
    'رسوم قريبلك',
    'مبيعات قريبلك',
    'طلبات يدوي',
    'مكتملة يدوي',
    'رسوم يدوي',
    'مبيعات يدوي',
    'طلبات واتساب',
    'مكتملة واتساب',
    'رسوم واتساب',
    'مبيعات واتساب',
  ]));
  sheet.appendRow([
    TextCellValue(driver.name),
    ..._statsCells(_computeUserExportStats(orders)),
  ]);
  sheet.appendRow([]);

  _appendDetailedOrdersSection(sheet, orders);

  final encoded = workbook.encode();
  return Uint8List.fromList(encoded ?? const <int>[]);
}
