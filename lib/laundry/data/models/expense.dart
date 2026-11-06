/// Kategori pengeluaran operasional laundry yang paling umum.
const List<String> kExpenseCategories = [
  'Deterjen & sabun',
  'Pewangi & pelembut',
  'Plastik & hanger',
  'Listrik',
  'Air',
  'Gas',
  'Gaji karyawan',
  'Sewa tempat',
  'Perawatan mesin',
  'Bensin antar-jemput',
  'Lainnya',
];

class Expense {
  const Expense({
    this.id,
    required this.category,
    required this.amount,
    this.note = '',
    required this.spentAt,
  });

  final int? id;
  final String category;
  final int amount;
  final String note;
  final DateTime spentAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'category': category,
        'amount': amount,
        'note': note,
        'spent_at': spentAt.millisecondsSinceEpoch,
      };

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int,
        category: m['category'] as String,
        amount: m['amount'] as int,
        note: m['note'] as String? ?? '',
        spentAt: DateTime.fromMillisecondsSinceEpoch(m['spent_at'] as int),
      );
}
