import 'formatters.dart';

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// Rentang waktu [start, end) — end eksklusif.
class DayRange {
  const DayRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  factory DayRange.day(DateTime d) {
    final s = startOfDay(d);
    return DayRange(s, DateTime(s.year, s.month, s.day + 1));
  }

  /// Dari tanggal `first` sampai tanggal `last` (inklusif per hari).
  factory DayRange.dates(DateTime first, DateTime last) {
    final s = startOfDay(first);
    final l = startOfDay(last);
    return DayRange(s, DateTime(l.year, l.month, l.day + 1));
  }

  /// Jumlah hari kalender yang dicakup.
  int get dayCount {
    var n = 0;
    var d = start;
    while (d.isBefore(end)) {
      n++;
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return n;
  }

  DateTime get lastDay => DateTime(end.year, end.month, end.day - 1);

  String get label {
    if (dayCount <= 1) return dateMedium(start);
    if (start.year == lastDay.year) return '${dayMonth(start)} – ${dateShort(lastDay)}';
    return '${dateShort(start)} – ${dateShort(lastDay)}';
  }

  @override
  bool operator ==(Object other) => other is DayRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

enum ReportPeriod {
  today('Hari ini'),
  yesterday('Kemarin'),
  last7('7 hari terakhir'),
  thisMonth('Bulan ini'),
  custom('Pilih tanggal');

  const ReportPeriod(this.label);
  final String label;

  /// Untuk [custom] kembalikan null — rentang dipilih pengguna.
  DayRange? rangeFor(DateTime now) {
    final today = startOfDay(now);
    switch (this) {
      case ReportPeriod.today:
        return DayRange.day(today);
      case ReportPeriod.yesterday:
        return DayRange.day(DateTime(today.year, today.month, today.day - 1));
      case ReportPeriod.last7:
        return DayRange.dates(DateTime(today.year, today.month, today.day - 6), today);
      case ReportPeriod.thisMonth:
        return DayRange.dates(DateTime(today.year, today.month, 1), today);
      case ReportPeriod.custom:
        return null;
    }
  }
}
