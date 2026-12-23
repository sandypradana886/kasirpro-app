import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/number_code.dart';

/// Format nomor transaksi: TRX-yyMMdd-NNNN (urut per hari).
String saleNumberPrefix(DateTime at) => 'TRX-${DateFormat('yyMMdd').format(at)}-${NumberCode.prefix}';

String formatSaleNumber(DateTime at, int sequence) => '${saleNumberPrefix(at)}${sequence.toString().padLeft(4, '0')}';

/// Harus dipanggil di dalam transaksi database yang sama dengan INSERT sale,
/// agar nomor tidak bentrok. Kolom `number` juga UNIQUE sebagai pengaman.
Future<String> nextSaleNumber(DatabaseExecutor txn, DateTime at) async {
  final prefix = saleNumberPrefix(at);
  final rows = await txn.rawQuery(
    'SELECT number FROM sales WHERE number GLOB ? ORDER BY number DESC LIMIT 1',
    ['$prefix[0-9]*'],
  );
  var next = 1;
  if (rows.isNotEmpty) {
    final last = rows.first['number'] as String;
    next = (int.tryParse(RegExp(r'^\d+').stringMatch(last.substring(prefix.length)) ?? '') ?? 0) + 1;
  }
  return formatSaleNumber(at, next);
}
